;;; Tests for (vhc runtime thunk). An rt- test: make test runs it
;;; against both variants (it uses nothing from prims, so both must
;;; give the same results).
(import (chezscheme) (tests harness) (vhc runtime exception)
        (vhc runtime thunk)
        (only (vhc runtime thread) current-thread thread-blackhole make-blackhole
                                  blackhole? blackhole-owner))

;;; Exports

(define (sort-symbols xs)
  (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b)))
             xs))

(define exports (environment-symbols (environment '(vhc runtime thunk))))

;; make-thunkK, thunkK? and the sJ accessors, J = 2...K, for K = 2...8.
(define (child-names k)
  (cons* (string->symbol (format "make-thunk~a" k))
         (string->symbol (format "thunk~a?" k))
         (apply append
                (map (lambda (j)
                       (list (string->symbol (format "thunk~a-s~a" k j))
                             (string->symbol (format "thunk~a-s~a-set!" k j))))
                     (cddr (iota (+ k 1)))))))

;; The list is a contract: codegen (S04) emits these names.
(check-equal! "exports"
              (sort-symbols
               (append
                '(thunk? thunk-code thunk-code-set! thunk-s1 thunk-s1-set!
                  make-thunk1 thunk1?
                  make-thunkv thunkv? thunkv-fvs thunkv-fvs-set!
                  current-blackhole switch-blackhole!
                  set-blackhole-hooks! wake-thunk-waiters!
                  remove-from-blackhole-queue!
                  blackhole-waiters? blackhole-waiters-blackhole
                  blackhole-waiters-length
                  frozen? frozen-resume frozen-dhead frozen-stop frozen-running
                  frozen-waiters frozen-metacont frozen-frames freeze-update-list!
                  resumed? resumed-owner resumed-rec resumed-outer retire-record!
                  force-thunk whnf
                  thunk-state update-list-head set-update-list-head!
                  window-open?)
                (apply append (map child-names '(2 3 4 5 6 7 8)))))
              (sort-symbols exports))

;; Importing it next to (chezscheme) gives no duplicate import. This is
;; why the entry point is whnf, not force.
(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

(check-equal! "no export is a keyword" '()
              (filter (lambda (x)
                        (guard (e [else #t])
                          (eval x (environment '(vhc runtime thunk)))
                          #f))
                      exports))

;;; Helpers

;; A code procedure that gives fv1.
(define (code-fv1 t fv1) fv1)

;; A code procedure that counts its runs in box b and gives fv1.
(define (counting-code b)
  (lambda (t fv1)
    (set-box! b (+ (unbox b) 1))
    fv1))

;; What the call (f) raises, or #f if it returns.
(define (raised f)
  (call/cc
   (lambda (k)
     (with-exception-handler
      (lambda (c) (k c))
      (lambda () (f) #f)))))

;;; Predicates

(define-record-type other (fields a) (sealed #t))

;; One instance of each kind, as (name . thunk).
(define instances
  (list
   (cons "thunk1" (make-thunk1 code-fv1 0))
   (cons "thunk2" (make-thunk2 code-fv1 0 0))
   (cons "thunk3" (make-thunk3 code-fv1 0 0 0))
   (cons "thunk4" (make-thunk4 code-fv1 0 0 0 0))
   (cons "thunk5" (make-thunk5 code-fv1 0 0 0 0 0))
   (cons "thunk6" (make-thunk6 code-fv1 0 0 0 0 0 0))
   (cons "thunk7" (make-thunk7 code-fv1 0 0 0 0 0 0 0))
   (cons "thunk8" (make-thunk8 code-fv1 0 0 0 0 0 0 0 0))
   (cons "thunkv" (make-thunkv code-fv1 0 (make-vector 8 0)))))

(define kind-predicates
  (list (cons "thunk1" thunk1?) (cons "thunk2" thunk2?) (cons "thunk3" thunk3?)
        (cons "thunk4" thunk4?) (cons "thunk5" thunk5?) (cons "thunk6" thunk6?)
        (cons "thunk7" thunk7?) (cons "thunk8" thunk8?) (cons "thunkv" thunkv?)))

(for-each
 (lambda (i)
   (let ([name (car i)] [t (cdr i)])
     (check! (string-append "thunk?: " name) (thunk? t))
     (check-equal! (string-append "uid: " name)
                   (string->symbol (string-append "vhc:" name))
                   (record-type-uid (record-rtd t)))
     (for-each
      (lambda (p)
        (check-equal! (format "~a? on ~a" (car p) name)
                      (string=? (car p) name)
                      ((cdr p) t)))
      kind-predicates)))
 instances)

(for-each
 (lambda (x)
   (check! (format "thunk?: not ~s" (car x)) (not (thunk? (cdr x)))))
 (list (cons "fixnum" 0) (cons "pair" (cons 1 2)) (cons "()" '())
       (cons "procedure" code-fv1) (cons "record" (make-other 1))
       (cons "the blackhole" (current-blackhole))))

(check! "blackhole?: the current one" (blackhole? (current-blackhole)))
(check! "blackhole?: not a thunk" (not (blackhole? (make-thunk1 code-fv1 0))))
(check-equal! "uid: blackhole" 'vhc:blackhole
              (record-type-uid (record-rtd (current-blackhole))))
(check! "the current blackhole is the current thread's"
        (eq? (current-blackhole) (thread-blackhole (current-thread))))
(check! "the current blackhole's owner is the current thread"
        (eq? (current-thread) (blackhole-owner (current-blackhole))))

;;; Sizes (spec §8.10)

;; Everything static exists before the collect. After it, it is old,
;; so (compute-size x 0) counts only the fresh record (and the fresh
;; vector of a thunkv).
(collect (collect-maximum-generation))

(let ([sizes
       (list (compute-size (make-thunk1 code-fv1 1) 0)
             (compute-size (make-thunk2 code-fv1 1 2) 0)
             (compute-size (make-thunk3 code-fv1 1 2 3) 0)
             (compute-size (make-thunk4 code-fv1 1 2 3 4) 0)
             (compute-size (make-thunk5 code-fv1 1 2 3 4 5) 0)
             (compute-size (make-thunk6 code-fv1 1 2 3 4 5 6) 0)
             (compute-size (make-thunk7 code-fv1 1 2 3 4 5 6 7) 0)
             (compute-size (make-thunk8 code-fv1 1 2 3 4 5 6 7 8) 0))])
  (check-equal! "sizes: thunk1...thunk8" '(32 32 48 48 64 64 80 80) sizes))

(check-equal! "sizes: thunkv, 9 free variables" 112
              (compute-size (make-thunkv code-fv1 1 (make-vector 8 2)) 0))

;;; Sharing

(let* ([b (box 0)]
       [t (make-thunk1 (counting-code b) 'v)])
  (check-equal! "share: state before" 'unevaluated (thunk-state t))
  (check-equal! "share: first force" 'v (force-thunk t))
  (check-equal! "share: second force" 'v (force-thunk t))
  (check-equal! "share: whnf" 'v (whnf t))
  (check-equal! "share: code ran once" 1 (unbox b))
  (check-equal! "share: state after" 'evaluated (thunk-state t))
  (check-equal! "share: code is #f" #f (thunk-code t))
  (check-equal! "share: s1 holds the value" 'v (thunk-s1 t)))

(let* ([b (box 0)]
       [t (make-thunk1 (counting-code b) 'w)])
  (check-equal! "share: whnf first" 'w (whnf t))
  (check-equal! "share: then force-thunk" 'w (force-thunk t))
  (check-equal! "share: code ran once (whnf)" 1 (unbox b)))

;;; All arities, with the contract's clearing

;; Each code procedure follows the contract: it copies slots 2...K,
;; clears them with 0, then reads them again (they must be 0) and gives
;; the sum. seen holds what it read after clearing.
(define seen (box #f))

(define (sum xs) (fold-left + 0 xs))

;; For K = 2...8: (getters . setters) of slots 2...K.
(define slot-accessors
  (list
   (cons 2 (cons (list thunk2-s2) (list thunk2-s2-set!)))
   (cons 3 (cons (list thunk3-s2 thunk3-s3)
                 (list thunk3-s2-set! thunk3-s3-set!)))
   (cons 4 (cons (list thunk4-s2 thunk4-s3 thunk4-s4)
                 (list thunk4-s2-set! thunk4-s3-set! thunk4-s4-set!)))
   (cons 5 (cons (list thunk5-s2 thunk5-s3 thunk5-s4 thunk5-s5)
                 (list thunk5-s2-set! thunk5-s3-set! thunk5-s4-set!
                       thunk5-s5-set!)))
   (cons 6 (cons (list thunk6-s2 thunk6-s3 thunk6-s4 thunk6-s5 thunk6-s6)
                 (list thunk6-s2-set! thunk6-s3-set! thunk6-s4-set!
                       thunk6-s5-set! thunk6-s6-set!)))
   (cons 7 (cons (list thunk7-s2 thunk7-s3 thunk7-s4 thunk7-s5 thunk7-s6
                       thunk7-s7)
                 (list thunk7-s2-set! thunk7-s3-set! thunk7-s4-set!
                       thunk7-s5-set! thunk7-s6-set! thunk7-s7-set!)))
   (cons 8 (cons (list thunk8-s2 thunk8-s3 thunk8-s4 thunk8-s5 thunk8-s6
                       thunk8-s7 thunk8-s8)
                 (list thunk8-s2-set! thunk8-s3-set! thunk8-s4-set!
                       thunk8-s5-set! thunk8-s6-set! thunk8-s7-set!
                       thunk8-s8-set!)))))

(define constructors
  (list (cons 2 make-thunk2) (cons 3 make-thunk3) (cons 4 make-thunk4)
        (cons 5 make-thunk5) (cons 6 make-thunk6) (cons 7 make-thunk7)
        (cons 8 make-thunk8)))

;; The code of a thunkK: copy, clear, sum.
(define (sum-code getters setters)
  (lambda (t fv1)
    (let ([fvs (map (lambda (get) (get t)) getters)])
      (for-each (lambda (set) (set t 0)) setters)
      (set-box! seen (map (lambda (get) (get t)) getters))
      (+ fv1 (sum fvs)))))

;; thunk1: nothing to clear.
(let ([t (make-thunk1 (lambda (t fv1) (+ fv1 1)) 41)])
  (check-equal! "arity 1: value" 42 (force-thunk t))
  (check-equal! "arity 1: s1 holds the value" 42 (thunk-s1 t)))

(for-each
 (lambda (k)
   (let* ([acc (cdr (assv k slot-accessors))]
          [getters (car acc)]
          [setters (cdr acc)]
          [fvs (map (lambda (i) (* 10 (+ i 1))) (iota k))]
          [t (apply (cdr (assv k constructors))
                    (sum-code getters setters) fvs)])
     (set-box! seen #f)
     (check-equal! (format "arity ~a: value" k) (sum fvs) (force-thunk t))
     (check-equal! (format "arity ~a: slots 2...K are 0 inside" k)
                   (make-list (- k 1) 0) (unbox seen))
     (check-equal! (format "arity ~a: slots 2...K are 0 after" k)
                   (make-list (- k 1) 0)
                   (map (lambda (get) (get t)) getters))
     (check-equal! (format "arity ~a: s1 holds the value" k)
                   (sum fvs) (thunk-s1 t))))
 '(2 3 4 5 6 7 8))

;; thunkv: one write clears fv2...fvK.
(define (vector-code t fv1)
  (let ([fvs (thunkv-fvs t)])
    (thunkv-fvs-set! t 0)
    (set-box! seen (thunkv-fvs t))
    (+ fv1 (sum (vector->list fvs)))))

(for-each
 (lambda (k)
   (let ([t (make-thunkv vector-code 1 (make-vector (- k 1) 2))])
     (set-box! seen #f)
     (check-equal! (format "thunkv ~a: value" k) (+ 1 (* 2 (- k 1)))
                   (force-thunk t))
     (check-equal! (format "thunkv ~a: fvs is 0 inside" k) 0 (unbox seen))
     (check-equal! (format "thunkv ~a: fvs is 0 after" k) 0 (thunkv-fvs t))
     (check-equal! (format "thunkv ~a: s1 holds the value" k)
                   (+ 1 (* 2 (- k 1))) (thunk-s1 t))))
 '(9 20))

;;; Values of any kind

(let ([f (lambda (x) x)] [r (make-other 1)] [p (cons 1 2)])
  (for-each
   (lambda (c)
     (let* ([name (car c)]
            [v (cdr c)]
            [t (make-thunk1 code-fv1 v)])
       (check! (format "value ~a: force gives it" name) (eq? v (force-thunk t)))
       (check! (format "value ~a: again" name) (eq? v (force-thunk t)))
       (check-equal! (format "value ~a: evaluated" name) 'evaluated
                     (thunk-state t))))
   (list (cons "procedure" f) (cons "record" r) (cons "fixnum 0" 0)
         (cons "#f" #f) (cons "()" '()) (cons "pair" p)))
  (check! "value: a procedure stays procedure?"
          (procedure? (force-thunk (make-thunk1 code-fv1 f)))))

;;; Nested forces and the update list

(let ([saved (update-list-head)])
  (check-equal! "head: #f at the start" #f saved)
  (letrec* ([inside (box #f)]
            [c (make-thunk1
                (lambda (t fv1)
                  (set-box! inside
                            (list (eq? (update-list-head) c)
                                  (eq? (thunk-s1 c) b)
                                  (eq? (thunk-s1 b) a)
                                  (eq? (thunk-s1 a) saved)
                                  (thunk-state a) (thunk-state b)
                                  (thunk-state c)))
                  fv1)
                3)]
            [b (make-thunk1 (lambda (t fv1) (+ fv1 (force-thunk c))) 2)]
            [a (make-thunk1 (lambda (t fv1) (+ fv1 (force-thunk b))) 1)])
    (check-equal! "nested: value" 6 (force-thunk a))
    (check-equal! "nested: links inside c"
                  '(#t #t #t #t evaluating evaluating evaluating)
                  (unbox inside))
    (check-equal! "nested: head restored" saved (update-list-head))
    (check-equal! "nested: all evaluated" '(evaluated evaluated evaluated)
                  (map thunk-state (list a b c)))
    (check-equal! "nested: s1 holds the values" '(6 5 3)
                  (list (thunk-s1 a) (thunk-s1 b) (thunk-s1 c)))
    (check-equal! "nested: values (shared)" '(6 5 3)
                  (map force-thunk (list a b c)))))

;;; <<loop>>

(let* ([saved (update-list-head)]
       [t (make-thunk1 (lambda (t fv1) (force-thunk t)) 0)]
       [c (raised (lambda () (force-thunk t)))])
  (check! "loop: haskell-exception?" (haskell-exception? c))
  (check! "loop: serious-condition?" (serious-condition? c))
  (check-equal! "loop: payload" 'NonTermination (haskell-exception-payload c))
  (check-equal! "loop: message" "<<loop>>" (condition-message c))
  (check-equal! "loop: guard catches it" 'NonTermination
                (guard (e [(haskell-exception? e) (haskell-exception-payload e)])
                  (force-thunk (make-thunk1 (lambda (t fv1) (whnf t)) 0))))
  (check-equal! "loop: left evaluating" 'evaluating (thunk-state t))
  (check! "loop: code is the current blackhole" (eq? (current-blackhole) (thunk-code t)))
  ;; The guard case above left its own thunk on the list, above t.
  (check! "loop: head is a thunk" (thunk? (update-list-head)))
  (set-update-list-head! saved)
  (check-equal! "loop: head restored by the test" saved (update-list-head)))

;; The head right after the raise is the looping thunk.
(let* ([saved (update-list-head)]
       [t (make-thunk1 (lambda (t fv1) (force-thunk t)) 0)])
  (raised (lambda () (force-thunk t)))
  (check! "loop: head is the thunk" (eq? t (update-list-head)))
  (check-equal! "loop: its link is the old head" saved (thunk-s1 t))
  (set-update-list-head! saved))

;;; A Chez error out of a thunk leaves it blackholed. A Haskell
;;; exception caught by catch# re-raises instead (rt-control.ss).

(let* ([saved (update-list-head)]
       [t (make-thunk1 (lambda (t fv1) (error 'boom "x")) 0)]
       [c (raised (lambda () (force-thunk t)))])
  (check! "raise: caught" (error? c))
  (check! "raise: not a haskell exception" (not (haskell-exception? c)))
  (check-equal! "raise: left evaluating" 'evaluating (thunk-state t))
  (check! "raise: head is the thunk" (eq? t (update-list-head)))
  ;; Forcing it again says <<loop>>: catch# never sees a Chez error,
  ;; so nothing updates the thunk.
  (let ([c2 (raised (lambda () (force-thunk t)))])
    (check! "raise: second force is <<loop>>" (haskell-exception? c2))
    (check-equal! "raise: second force message" "<<loop>>"
                  (condition-message c2)))
  (set-update-list-head! saved))

(let* ([saved (update-list-head)]
       [inner (make-thunk1 (lambda (t fv1) (raise 'oops)) 0)]
       [outer (make-thunk1 (lambda (t fv1) (force-thunk inner)) 0)]
       [c (raised (lambda () (force-thunk outer)))])
  (check-equal! "raise nested: caught" 'oops c)
  (check-equal! "raise nested: both evaluating" '(evaluating evaluating)
                (list (thunk-state outer) (thunk-state inner)))
  (check! "raise nested: head is inner" (eq? inner (update-list-head)))
  (check! "raise nested: inner links to outer" (eq? outer (thunk-s1 inner)))
  (check-equal! "raise nested: outer links to the old head" saved
                (thunk-s1 outer))
  (set-update-list-head! saved))

;; Mutual loop: A forces B, B forces A.
(let ([saved (update-list-head)])
  (letrec* ([a (make-thunk1 (lambda (t fv1) (force-thunk b)) 0)]
            [b (make-thunk1 (lambda (t fv1) (force-thunk a)) 0)])
    (let ([c (raised (lambda () (force-thunk a)))])
      (check! "mutual loop: <<loop>>" (haskell-exception? c))
      (check-equal! "mutual loop: both evaluating" '(evaluating evaluating)
                    (list (thunk-state a) (thunk-state b)))
      (check! "mutual loop: head is B" (eq? b (update-list-head)))
      (check! "mutual loop: B links to A" (eq? a (thunk-s1 b)))
      (check-equal! "mutual loop: A links to the old head" saved
                    (thunk-s1 a))))
  (set-update-list-head! saved))

;; A catch inside an enclosing thunk: the pop is by link, so the outer
;; update puts the head back. The inner thunk stays blackholed.
(let* ([saved (update-list-head)]
       [inner (make-thunk1 (lambda (t fv1) (error 'boom "x")) 0)]
       [outer (make-thunk1 (lambda (t fv1)
                             (guard (e [(error? e) 'caught])
                               (force-thunk inner)))
                           0)])
  (check-equal! "catch inside: outer value" 'caught (force-thunk outer))
  (check-equal! "catch inside: outer evaluated" 'evaluated (thunk-state outer))
  (check-equal! "catch inside: head restored" saved (update-list-head))
  (check-equal! "catch inside: inner evaluating" 'evaluating
                (thunk-state inner))
  (check! "catch inside: inner still links to outer"
          (eq? outer (thunk-s1 inner))))

;; raise-continuable with a handler that returns: the code goes on and
;; the thunk updates.
(let* ([saved (update-list-head)]
       [t (make-thunk1 (lambda (t fv1) (+ fv1 (raise-continuable 'more))) 1)]
       [v (with-exception-handler (lambda (c) 41) (lambda () (force-thunk t)))])
  (check-equal! "raise-continuable: value" 42 v)
  (check-equal! "raise-continuable: evaluated" 'evaluated (thunk-state t))
  (check-equal! "raise-continuable: head restored" saved (update-list-head)))

;;; Unsupported states (M4)

(let ([t (make-thunk1 code-fv1 0)])
  (thunk-code-set! t 'frozen)
  (check-error! "frozen: force-thunk raises" (lambda () (force-thunk t)))
  (check-error! "frozen: thunk-state raises" (lambda () (thunk-state t)))
  (check! "frozen: not a haskell exception"
          (not (haskell-exception? (raised (lambda () (force-thunk t)))))))

;; The update-time check (update-slow) fires only if code changes while
;; the thunk runs: waiters or resumed. A code procedure that breaks the
;; contract can show it is there. The update tests code before its
;; writes, so on a state it doesn't know it writes nothing: t stays on
;; the list, with its link and the bad code.
(let* ([saved (update-list-head)]
       [t (make-thunk1 (lambda (t fv1) (thunk-code-set! t 'waiters) fv1) 0)])
  (check-error! "update: changed code raises" (lambda () (force-thunk t)))
  (check-equal! "update: head left at t" t (update-list-head))
  (check-equal! "update: link kept" saved (thunk-s1 t))
  (check-equal! "update: nothing written" 'waiters (thunk-code t))
  (set-update-list-head! saved))

;;; CAF

(define caf-runs (box 0))
(define caf (make-thunk1 (counting-code caf-runs) 'caf))

(check-equal! "caf: first force" 'caf (whnf caf))
(check-equal! "caf: second force" 'caf (whnf caf))
(check-equal! "caf: code ran once" 1 (unbox caf-runs))

;;; letrec back-patching

(let ([t (make-thunk2 (lambda (t fv1)
                        (let ([fv2 (thunk2-s2 t)])
                          (thunk2-s2-set! t 0)
                          (list fv1 fv2)))
                      0 0)])
  (thunk-s1-set! t 'a)
  (thunk2-s2-set! t t)
  (let ([v (force-thunk t)])
    (check-equal! "back-patch: fv1" 'a (car v))
    (check! "back-patch: fv2 is the thunk itself" (eq? t (cadr v)))))

;;; whnf on values that are not thunks

(for-each
 (lambda (v)
   (check! (format "whnf: identity on ~s" v) (eq? v (whnf v))))
 (list 0 #f '() 'x (make-blackhole #f) code-fv1 (make-other 1)))

;;; Inlining (both variants)

;; Does the s-expression x hold a symbol named name? By name, since a
;; call that is not inlined shows up as a gensym, like
;; ($top-level-value '#{force-thunk ...}).
(define (holds? x name)
  (cond
    [(symbol? x) (string=? (symbol->string x) name)]
    [(pair? x) (or (holds? (car x) name) (holds? (cdr x) name))]
    [else #f]))

;; The code of (lambda args body) at optimize level n, with thunk
;; imported.
(define (optimize-code n args body)
  (parameterize ([optimize-level n])
    (expand/optimize
     `(lambda ,args (import (vhc runtime thunk)) ,body))))

(check! "inline: a call that stays is seen"
        (holds? `($top-level-value ',(gensym "force-thunk")) "force-thunk"))

(for-each
 (lambda (n)
   (let ([pred (optimize-code n '(x) '(thunk? x))]
         [sealed (optimize-code n '(x) '(thunk3? x))]
         [w (optimize-code n '(x) '(whnf x))]
         [f (optimize-code n '(x) '(force-thunk x))])
     (check! (format "inline ~a: thunk? is record?" n) (holds? pred "record?"))
     (check! (format "inline ~a: thunk? is not called" n)
             (not (holds? pred "thunk?")))
     (check! (format "inline ~a: thunk3? is $sealed-record?" n)
             (holds? sealed "$sealed-record?"))
     (check! (format "inline ~a: whnf is not called" n) (not (holds? w "whnf")))
     (check! (format "inline ~a: whnf tests record?" n) (holds? w "record?"))
     (check! (format "inline ~a: whnf calls force-thunk" n)
             (holds? w "force-thunk"))
     ;; D77: generated code never holds the claim. force-thunk stays a
     ;; call.
     (check! (format "inline ~a: force-thunk stays a call" n)
             (holds? f "force-thunk"))))
 '(2 3))
