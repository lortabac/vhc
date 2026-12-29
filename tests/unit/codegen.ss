;;; (vhc backend codegen) and the .so of vhc-backend compile (spec §9.1,
;;; S04.T01 to T06c): forms of hand-built IR compared as datums, slot
;;; clearing, then tests/codegen/funs.vcore, thunks.vcore, data.vcore
;;; (with datalib.vcore), tuples.vcore, cont.vcore, foreign.vcore (with
;;; tests/lower/foreign.vcore), labels.vcore and xcall.vcore (with
;;; xcalllib.vcore) compiled at levels 3 and 2, loaded in this process
;;; and called, a lazy list in constant memory, joins that make no
;;; closure, then the same through bin/vhc-backend.
;;; Last, static.vcore: the static table inserts.
(import (chezscheme) (tests harness) (tests unit-util) (tests iface-stubs)
        (vhc core read)
        (only (vhc core text) diag->line)
        (vhc backend lower)
        (vhc backend ir-lint)
        (vhc backend codegen)
        (only (vhc backend core-iface) named-tycons)
        (only (vhc backend ir-iface) ir->iface)
        (only (vhc backend imports) tycons->imports ifaces->imports)
        (only (vhc backend names) decode-thunk-code decode-local top-symbol rtd-symbol)
        (only (vhc backend iface) con-uid)
        (only (vhc backend statics) static-key)
        (only (vhc runtime apply) apply1)
        (only (vhc runtime thunk) whnf thunk-state update-list-head
              set-update-list-head! make-thunk1 thunk?)
        (only (vhc runtime exception) haskell-exception? haskell-exception-payload
              haskell-panic? haskell-panic-message)
        (only (vhc runtime ffi) make-string-literal string-literal-address foreign-label)
        (only (vhc runtime prims) pinned-bytevector-address make-pinned-bytevector)
        (only (vhc runtime rts) rts:RtsFlags)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types iface) iface:)
        (prefix (ychr ground-types ir) ir:))

(define work "build/test-codegen")

;; The forms of codegen are (import …) then one let-syntax around the
;; rest (Note [Module forms]). unwrap takes the let-syntax away, so
;; the tests can compare the forms.
(define (unwrap forms) (cons (car forms) (cddr (cadr forms))))

;; The names (vhc runtime) exports, as vhc-backend reads them.
(define runtime-names
  (begin
    (environment '(vhc runtime))
    (library-exports '(vhc runtime))))

;; The unwrapped forms of the IR module m, with no imported types.
(define (unwrapped-forms m)
  (unwrap (module->forms m (tycons->imports '()) runtime-names)))

;; The same with a made-up runtime that exports names.
(define (forms-with names m) (unwrap (module->forms m (tycons->imports '()) names)))

(system (string-append "rm -rf " work " && mkdir -p " work))

;;; Hand-built IR

(define (top-name occ) (core:make-e "main" "M" occ))
(define (local-var occ n rep evaluated?) (ir:make-var (core:make-l occ n) rep evaluated?))
(define (int-var occ n) (local-var occ n core:int #t))
(define (zero-var occ n) (local-var occ n core:zero #t))
(define (fun-var occ n) (local-var occ n core:lifted #t))
(define (top-var occ) (ir:make-var (top-name occ) core:lifted #t))
(define (use v) (ir:make-use v))
(define (atom a) (ir:make-atom a))
(define (int n) (ir:make-lit (core:make-num core:int n)))
(define (fun params body) (ir:make-fun params body #f))
(define (known-fun params body) (ir:make-fun params body #t))
(define (top occ rhs) (ir:make-top (top-var occ) rhs))

;; The module main:M with the tops and the strings.
(define (module-of tops strings)
  (ir:make-module "main" "M" 1 '() '() tops strings '() '()))

;; The forms of a module with a top f, a fun with params and body,
;; then a top io that f may call.
(define (fun-forms params body)
  (unwrapped-forms (module-of (list (top "f" (fun params body)) io-top) '())))

;; The define of f in those forms (after its thunk codes), and its
;; lambda, and the lambda's body.
(define (fun-code params body)
  (find (lambda (f) (eq? (cadr f) 'main:M.f)) (cdr (fun-forms params body))))
(define (lambda-code params body) (caddr (fun-code params body)))
(define (body-code params body) (caddr (lambda-code params body)))

(define x (int-var "x" 0))
(define state (zero-var "s" 1))

;; io = fun [s] 42: a top with a dummy.
(define io-top (top "io" (fun (list state) (atom (int 42)))))

;; The message of what (thunk) raises, or "no error".
(define (error-text thunk)
  (guard (c [(message-condition? c) (condition-message c)])
    (thunk)
    "no error"))

(check-equal! "import first, then strings in order, then tops"
              '((import (vhc runtime))
                (define main:M.%s0
                  (string-literal-address (make-string-literal '#vu8(104 105))))
                (define main:M.%s1 (string-literal-address (make-string-literal '#vu8())))
                (define main:M.f (lambda (x%0) x%0))
                (define main:M.h main:M.%s1))
              (unwrapped-forms
               (module-of (list (top "f" (fun (list x) (atom (use x))))
                                (ir:make-top (ir:make-var (top-name "h") core:addr #t)
                                             (ir:make-string 1)))
                          (list #vu8(104 105) #vu8()))))

(check-equal! "a top keeps its dummy; atoms"
              '(define main:M.f (lambda (s%1 x%0) main:M.%s0))
              (fun-code (list state x) (atom (ir:make-str 0))))

(check-equal! "void is 0, nulladdr is 0, a char its code, a zero var 0"
              '(0 0 97 0)
              (map (lambda (a) (body-code (list x state) (atom a)))
                   (list ir:void (ir:make-lit core:nulladdr)
                         (ir:make-lit (core:make-char 97)) (use state))))

;; let h = FUN in h [void, x]: the call picks args by h's params.
(define (local-call fn-rhs)
  (let ([h (fun-var "h" 2)])
    (body-code (list x) (ir:make-let h fn-rhs (ir:make-call h (list ir:void (use x)))))))

(define y (int-var "y" 3))
(define state4 (zero-var "s" 4))

(check-equal! "known_calls: the zero param goes, and its arg"
              '(let ([h%2 (lambda (y%3) y%3)]) (h%2 x%0))
              (local-call (known-fun (list state4 y) (atom (use y)))))
(check-equal! "no known_calls: all params stay, void is 0"
              '(let ([h%2 (lambda (s%4 y%3) y%3)]) (h%2 0 x%0))
              (local-call (fun (list state4 y) (atom (use y)))))
(check-equal! "known_calls, a non-zero param gets void: by the callee's reps"
              '(let ([h%2 (lambda (y%3) y%3)]) (h%2 0))
              (local-call (known-fun (list y state4) (atom (use y)))))

(let* ([h (fun-var "h" 2)]
       [rhs (known-fun (list state4 (zero-var "t" 5)) (atom (int 1)))])
  (check-equal! "known_calls, all zero: the first stays"
                '(let ([h%2 (lambda (s%4) 1)]) (h%2 0))
                (body-code (list x)
                           (ir:make-let h rhs (ir:make-call h (list ir:void ir:void))))))

;; A dropped param used in the body is 0, never a free name: passed
;; to a top, to an apply, and as the tail atom.
(define (passes-state body) (known-fun (list state4 y) body))
(define pass-to-top (ir:make-call (top-var "io") (list (use state4))))
(define pass-to-apply (ir:make-apply (top-var "io") (list (use state4))))

(check-equal! "dropped param passed on: to a top, to an apply, as the tail"
              '((let ([h%2 (lambda (y%3) (main:M.io 0))]) (h%2 x%0))
                (let ([h%2 (lambda (y%3) (apply1 main:M.io 0))]) (h%2 x%0))
                (let ([h%2 (lambda (y%3) 0)]) (h%2 x%0)))
              (map (lambda (body) (local-call (passes-state body)))
                   (list pass-to-top pass-to-apply (atom (use state4)))))
(check-equal! "dropped param passed on, all zero: the kept one is 0 too"
              '(let ([h%2 (lambda (s%4) (main:M.io 0))]) (h%2 0))
              (let ([h (fun-var "h" 2)]
                    [t5 (zero-var "t" 5)])
                (body-code (list x)
                           (ir:make-let h (known-fun (list state4 t5)
                                                     (ir:make-call (top-var "io")
                                                                   (list (use t5))))
                                        (ir:make-call h (list ir:void ir:void))))))

(check-equal! "a call of an own top"
              '((import (vhc runtime))
                (define main:M.f (lambda (x%0) (main:M.g x%0 0)))
                (define main:M.g (lambda (x%0 s%1) x%0)))
              (unwrapped-forms
               (module-of
                (list (top "f" (fun (list x)
                                    (ir:make-call (top-var "g") (list (use x) ir:void))))
                      (top "g" (fun (list x state) (atom (use x)))))
                '())))

(define imported (ir:make-var (core:make-e "u" "O" "g") core:lifted #t))

;; Imports where u:O.g is fun 3 (S04.T06c). Any vcore will do for
;; ifaces->imports: only its extdecls are read.
(define o-imports
  (let-values ([(v diags) (read-core-file "tests/codegen/funs.vcore")])
    (unless v (error 'o-imports "does not read"))
    (ifaces->imports v "stubs"
                     (list (iface:make-iface "u" "O" 0 0 0
                                             (list (iface:make-binder
                                                    "g" (iface:make-fun 3) core:lifted
                                                    #t))
                                             '() '() '() #f)))))

;; The define of main:M.f = fun params body, against o-imports.
(define (imported-code params body)
  (find (lambda (f) (eq? (cadr f) 'main:M.f))
        (unwrap (module->forms (module-of (list (top "f" (fun params body))) '())
                               o-imports runtime-names))))

(check-equal! "a call of an imported fun: every atom passed, void too"
              '(define main:M.f (lambda (x%0) (u:O.g x%0 0 x%0)))
              (imported-code (list x)
                             (ir:make-call imported (list (use x) ir:void (use x)))))
(check-equal! "a pap of an imported fun: a lambda of N - atoms params"
              '(define main:M.f
                 (lambda (x%0)
                   (let ([p%2 (lambda (%v1 %v2) (u:O.g x%0 %v1 %v2))]) p%2)))
              (let ([p (fun-var "p" 2)])
                (imported-code (list x)
                               (ir:make-let p (ir:make-pap imported (list (use x)))
                                            (atom (use p))))))
(check-equal! "an imported name with no fun kind is no callee"
              "no known fun"
              (error-text
               (lambda () (fun-code (list x) (ir:make-call imported (list (use x)))))))

(define fn (fun-var "g" 5))

(check-equal! "apply: apply1 to apply4, then apply-fn"
              '((apply1 g%5 x%0) (apply2 g%5 x%0 0) (apply3 g%5 x%0 0 1)
                (apply4 g%5 x%0 0 1 2) (apply-fn g%5 x%0 0 1 2 3))
              (let ([args (list (use x) ir:void (int 1) (int 2) (int 3))])
                (map (lambda (n)
                       (body-code (list x fn) (ir:make-apply fn (list-head args n))))
                     '(1 2 3 4 5))))

(check-equal! "a pap: a lambda of the rest"
              '((import (vhc runtime))
                (define main:M.f (lambda (x%0 s%1 y%3) x%0))
                (define main:M.p (lambda (%v1 %v2) (main:M.f 1 %v1 %v2))))
              (unwrapped-forms
               (module-of (list (top "f" (fun (list x state y) (atom (use x))))
                                (top "p" (ir:make-pap (top-var "f") (list (int 1)))))
                          '())))

(check-equal! "eval of a call, letrec of funs"
              '(letrec ([h%2 (lambda (y%3) (h%2 y%3))])
                 (let ([y%6 (h%2 x%0)]) y%6))
              (let ([h (fun-var "h" 2)]
                    [y6 (int-var "y" 6)])
                (body-code (list x)
                           (ir:make-letrec
                            (list (ir:make-bind h (fun (list y)
                                                       (ir:make-call h (list (use y))))))
                            (ir:make-eval y6 (ir:make-call h (list (use x)))
                                          (atom (use y6)))))))

;;; Prims (S04.T05, Note [Prims])

;; The body of f = fun params body, with a runtime that exports names.
(define (body-with names params body)
  (caddr (caddr (find (lambda (f) (eq? (cadr f) 'main:M.f))
                      (cdr (forms-with names
                                       (module-of (list (top "f" (fun params body)))
                                                  '())))))))

(define array (local-var "a" 7 core:unlifted #t))

;; The runtime has no readArray# yet, so the test makes one up.
(check-equal! "a primop: the zero args go"
              '(prim:readArray^ a%7 x%0)
              (body-with '(prim:readArray^) (list x array state)
                         (ir:make-prim (ir:make-primop "readArray#")
                                       (list (use array) (use x) (use state))
                                       ir:read_write_effect #f)))

(define plus-x
  (ir:make-prim (ir:make-primop "+#") (list (use x) (int 1)) ir:no_effect #f))

(check-equal! "a primop the runtime has: a call"
              '(prim:+^ x%0 1)
              (body-code (list x) plus-x))
(check-equal! "a primop the runtime lacks: a stub, no args"
              '(error 'vhc "unsupported primop +#")
              (body-with '() (list x) plus-x))
(check-equal! "a levpoly arg stays"
              '(prim:raise^ e%9)
              (let ([e (local-var "e" 9 core:lifted #f)])
                (body-with '(prim:raise^) (list e)
                           (ir:make-prim (ir:make-primop "raise#") (list (use e))
                                         ir:throws_exception #t))))
(check-equal! "an eval of a zero-result prim stays"
              '(let ([s%2 (prim:writeCharArray^ a%7 x%0 97)]) x%0)
              (let ([s2 (zero-var "s" 2)])
                (body-code (list x array state)
                           (ir:make-eval
                            s2
                            (ir:make-prim (ir:make-primop "writeCharArray#")
                                          (list (use array) (use x)
                                                (ir:make-lit (core:make-char 97))
                                                (use state))
                                          ir:read_write_effect #f)
                            (atom (use x))))))

(define d (local-var "d" 3 core:double #t))

;; A ccall of label, with arg reps args and result res.
(define (ccall label safety args res)
  (ir:make-foreign core:ccall safety (core:make-static label #t) args res))

;; A primcall of label.
(define (primcall label args res)
  (ir:make-foreign core:primcall core:safe (core:make-static label #t) args res))

;; The prim of the foreign op op on the atoms as.
(define (fprim op as) (ir:make-prim op as ir:read_write_effect #t))

(define double-io (core:make-tuple (list core:zero core:double)))

;; A fun [d, s] that calls label on d and s.
(define (double-fun label safety)
  (fun (list d state) (fprim (ccall label safety (list core:double core:zero) double-io)
                             (list (use d) (use state)))))

(check-equal! "a ccall: a define, the zero arg goes"
              '((import (vhc runtime))
                (define main:M.%f0 (foreign-call "sin" '(double) 'double 'unsafe))
                (define main:M.f (lambda (d%3 s%1) (main:M.%f0 d%3))))
              (unwrapped-forms (module-of (list (top "f" (double-fun "sin" core:unsafe)))
                                          '())))

;; The foreign-call of a ccall of "f" with result res, in the forms.
(define (result-of res)
  (caddr (cadr (unwrapped-forms
                (module-of (list (top "f" (fun (list state)
                                               (fprim (ccall "f" core:unsafe
                                                             (list core:zero) res)
                                                      (list (use state))))))
                           '())))))

(check-equal! "ccall results: one non-zero part, none"
              '((foreign-call "f" '() 'int 'unsafe) (foreign-call "f" '() 'void 'unsafe))
              (map result-of (list (core:make-tuple (list core:zero core:int))
                                   (core:make-tuple (list core:zero core:zero)))))

(check-equal! "ccalls: one define per signature and safety, in pre-order"
              '((import (vhc runtime))
                (define main:M.%f0 (foreign-call "cos" '(double) 'double 'unsafe))
                (define main:M.%f1 (foreign-call "sin" '(double) 'double 'unsafe))
                (define main:M.%f2 (foreign-call "cos" '(double) 'double 'safe))
                (define main:M.%f3 (foreign-call "cos" '(double) 'double 'interruptible))
                (define main:M.f
                  (lambda (d%3 s%1)
                    (let ([a%5 (main:M.%f0 d%3)]) (let ([b%6 (main:M.%f1 a%5)]) b%6))))
                (define main:M.g (lambda (d%3 s%1) (main:M.%f2 d%3)))
                (define main:M.h (lambda (d%3 s%1) (main:M.%f3 d%3)))
                (define main:M.i (lambda (d%3 s%1) (main:M.%f0 d%3))))
              (let ([a (local-var "a" 5 core:double #t)]
                    [b (local-var "b" 6 core:double #t)]
                    [op (lambda (label)
                          (ccall label core:unsafe (list core:double core:zero)
                                 double-io))])
                (unwrapped-forms
                 (module-of
                  (list (top "f" (fun (list d state)
                                      (ir:make-eval
                                       a (fprim (op "cos") (list (use d) (use state)))
                                       (ir:make-eval
                                        b (fprim (op "sin") (list (use a) (use state)))
                                        (atom (use b))))))
                        (top "g" (double-fun "cos" core:safe))
                        (top "h" (double-fun "cos" core:interruptible))
                        (top "i" (double-fun "cos" core:unsafe)))
                  '()))))

(let* ([addr (local-var "p" 8 core:addr #t)]
       [panic (lambda (label)
                (fprim (primcall label (list core:addr core:zero)
                                 (core:make-tuple (list core:zero core:zero)))
                       (list (use addr) (use state))))])
  (check-equal! "a primcall the runtime has: rts:L, the zero arg goes"
                '(rts:stg_paniczh p%8)
                (body-code (list addr state) (panic "stg_paniczh")))
  (check-equal! "a primcall the runtime lacks: a stub"
                '(error 'vhc "unsupported primcall stg_vhcProbe")
                (body-code (list addr state) (panic "stg_vhcProbe"))))

;; The error of a module with f = fun [x] (a ccall of "f" with arg reps
;; args and result res on the atoms as).
(define (bad-ccall args res as)
  (error-text (lambda ()
                (unwrapped-forms
                 (module-of
                  (list (top "f" (fun (list x)
                                      (fprim (ccall "f" core:unsafe args res) as))))
                  '())))))

(check-equal! "a lifted ccall arg: an internal error" "lifted foreign arg or result"
              (bad-ccall (list core:lifted) core:int (list (use x))))
(check-equal! "two non-zero ccall results: an internal error"
              "two non-zero foreign results"
              (bad-ccall (list core:int) (core:make-tuple (list core:int core:int))
                         (list (use x))))
(check-equal! "an unlifted ccall result: an internal error" "unlifted foreign result"
              (bad-ccall (list core:int) core:unlifted (list (use x))))

;;; case

(define (alt-lit n rhs) (ir:make-alt (core:make-alit (core:make-num core:int n)) '() rhs))
(define (alt-default rhs) (ir:make-alt core:default '() rhs))
(define (case-code alts) (body-code (list x) (ir:make-case (use x) alts)))

(check-equal! "case: alits and a default"
              '(case x%0 [(0) 1] [(5) 2] [else 3])
              (case-code (list (alt-default (atom (int 3)))
                               (alt-lit 0 (atom (int 1))) (alt-lit 5 (atom (int 2))))))
(check-equal! "case: no default"
              '(case x%0 [(0) 1] [else (error 'vhc "unreachable")])
              (case-code (list (alt-lit 0 (atom (int 1))))))
(check-equal! "case: a default alone reads nothing" 3
              (case-code (list (alt-default (atom (int 3))))))
(check-equal! "case: no alts is unreachable" '(error 'vhc "unreachable") (case-code '()))

;; case d of { DEFAULT -> 2; 0.0## -> 1; 0.5## -> 3 } as code.
(define double-case
  (let ([d (local-var "d" 8 core:double #t)]
        [alt (lambda (v n)
               (ir:make-alt (core:make-alit (core:make-num core:double v)) '()
                            (atom (int n))))])
    (body-code (list d)
               (ir:make-case (use d)
                             (list (alt-default (atom (int 2))) (alt 0 1) (alt 1/2 3))))))

(check-equal! "case: double alits compare with fl="
              '(cond [(fl= d%8 0.0) 1] [(fl= d%8 0.5) 3] [else 2])
              double-case)
(let ([f (eval `(lambda (d%8) ,double-case))])
  (check-equal! "case: -0.0 matches 0.0, as GHC's ==" '(1 1 3 2)
                (map f '(0.0 -0.0 0.5 +nan.0))))

;;; Thunks (S04.T02)

(define (lazy-var occ n) (local-var occ n core:lifted #f))
(define (thunk body) (ir:make-thunk body))
(define (apply-g as) (ir:make-apply (top-var "g") as))

;; The forms of a module with the one top f = fun params body.
(define (forms-of-f params body)
  (unwrapped-forms (module-of (list (top "f" (fun params body))) '())))

;; v1 … vn, Int# vars with serials 1 … n.
(define (int-vars n) (map (lambda (i) (int-var "v" (+ i 1))) (iota n)))

;; The forms of f = fun [vn … v1] (let t = thunk (apply g [vn … v1])
;; in eval r = t in r): a thunk with n free vars, which the body uses
;; in the reverse order of their serials.
(define (thunk-forms n)
  (let* ([vs (reverse (int-vars n))]
         [args (if (null? vs) (list (int 1)) (map use vs))]
         [t (lazy-var "t" 100)]
         [r (fun-var "r" 101)])
    (forms-of-f vs
                (ir:make-let t (thunk (apply-g args))
                             (ir:make-eval r (atom (use t)) (atom (use r)))))))

;; The define of f in forms of thunk-forms, for n free vars and the
;; allocation alloc.
(define (thunk-f n alloc)
  `(define main:M.f
     (lambda (,@(reverse (map (lambda (i) (string->symbol (format "v%~a" (+ i 1))))
                              (iota n))))
       (let ([t%100 ,alloc]) (let ([r%101 (whnf t%100)]) r%101)))))

(check-equal! "thunk, 0 free vars: a thunk1 with 0"
              `((import (vhc runtime))
                (define main:M.f%t0 (lambda (%t %n) (apply1 main:M.g 1)))
                ,(thunk-f 0 '(make-thunk1 main:M.f%t0 0)))
              (thunk-forms 0))
(check-equal! "thunk, 1 free var: nothing to clear"
              `((import (vhc runtime))
                (define main:M.f%t0 (lambda (%t v%1) (apply1 main:M.g v%1)))
                ,(thunk-f 1 '(make-thunk1 main:M.f%t0 v%1)))
              (thunk-forms 1))
(check-equal! "thunk, 2 free vars: slots by serial, read then cleared"
              `((import (vhc runtime))
                (define main:M.f%t0
                  (lambda (%t v%1)
                    (let ([v%2 (thunk2-s2 %t)])
                      (thunk2-s2-set! %t 0)
                      (apply2 main:M.g v%2 v%1))))
                ,(thunk-f 2 '(make-thunk2 main:M.f%t0 v%1 v%2)))
              (thunk-forms 2))
(check-equal! "thunk, 3 free vars: all reads, then all clears"
              `((import (vhc runtime))
                (define main:M.f%t0
                  (lambda (%t v%1)
                    (let ([v%2 (thunk3-s2 %t)] [v%3 (thunk3-s3 %t)])
                      (thunk3-s2-set! %t 0)
                      (thunk3-s3-set! %t 0)
                      (apply3 main:M.g v%3 v%2 v%1))))
                ,(thunk-f 3 '(make-thunk3 main:M.f%t0 v%1 v%2 v%3)))
              (thunk-forms 3))

;; The rhs of the first binding of the let form d.
(define (first-rhs d) (cadr (car (cadr d))))

;; The body of the lambda of the define d.
(define (define-body d) (caddr (caddr d)))

(let* ([forms (thunk-forms 8)]
       [body (define-body (cadr forms))])
  (check-equal! "thunk, 8 free vars: a thunk8"
                '(make-thunk8 main:M.f%t0 v%1 v%2 v%3 v%4 v%5 v%6 v%7 v%8)
                (first-rhs (define-body (caddr forms))))
  (check-equal! "thunk, 8 free vars: reads s2 to s8"
                '([v%2 (thunk8-s2 %t)] [v%3 (thunk8-s3 %t)] [v%4 (thunk8-s4 %t)]
                  [v%5 (thunk8-s5 %t)] [v%6 (thunk8-s6 %t)] [v%7 (thunk8-s7 %t)]
                  [v%8 (thunk8-s8 %t)])
                (cadr body))
  (check-equal! "thunk, 8 free vars: then clears them"
                '((thunk8-s2-set! %t 0) (thunk8-s3-set! %t 0) (thunk8-s4-set! %t 0)
                  (thunk8-s5-set! %t 0) (thunk8-s6-set! %t 0) (thunk8-s7-set! %t 0)
                  (thunk8-s8-set! %t 0))
                (list-head (cddr body) 7)))

(check-equal! "thunk, 9 free vars: a thunkv"
              `((import (vhc runtime))
                (define main:M.f%t0
                  (lambda (%t v%1)
                    (let ([%s (thunkv-fvs %t)])
                      (thunkv-fvs-set! %t 0)
                      (let ([v%2 (vector-ref %s 0)] [v%3 (vector-ref %s 1)]
                            [v%4 (vector-ref %s 2)] [v%5 (vector-ref %s 3)]
                            [v%6 (vector-ref %s 4)] [v%7 (vector-ref %s 5)]
                            [v%8 (vector-ref %s 6)] [v%9 (vector-ref %s 7)])
                        (apply-fn main:M.g v%9 v%8 v%7 v%6 v%5 v%4 v%3 v%2 v%1)))))
                ,(thunk-f 9 '(make-thunkv main:M.f%t0 v%1
                                          (vector v%2 v%3 v%4 v%5 v%6 v%7 v%8 v%9))))
              (thunk-forms 9))

;; K in pre-order: f = fun [x] (let a = thunk (let b = thunk (apply g
;; [x]) in apply g [b]) in let c = thunk (apply g [x]) in apply g [a,
;; c]).
(let* ([a (lazy-var "a" 2)]
       [b (lazy-var "b" 3)]
       [c (lazy-var "c" 4)]
       [forms (forms-of-f
               (list x)
               (ir:make-let a (thunk (ir:make-let b (thunk (apply-g (list (use x))))
                                                  (apply-g (list (use b)))))
                            (ir:make-let c (thunk (apply-g (list (use x))))
                                         (apply-g (list (use a) (use c))))))])
  (check-equal! "thunk K: pre-order, codes before the top"
                '((import (vhc runtime))
                  (define main:M.f%t0
                    (lambda (%t x%0)
                      (let ([b%3 (make-thunk1 main:M.f%t1 x%0)]) (apply1 main:M.g b%3))))
                  (define main:M.f%t1 (lambda (%t x%0) (apply1 main:M.g x%0)))
                  (define main:M.f%t2 (lambda (%t x%0) (apply1 main:M.g x%0)))
                  (define main:M.f
                    (lambda (x%0)
                      (let ([a%2 (make-thunk1 main:M.f%t0 x%0)])
                        (let ([c%4 (make-thunk1 main:M.f%t2 x%0)])
                          (apply2 main:M.g a%2 c%4))))))
                forms)
  (check-equal! "thunk K: the names decode"
                '((main:M.f . 0) (main:M.f . 1) (main:M.f . 2))
                (map (lambda (f)
                       (let ([p (decode-thunk-code (cadr f))])
                         (cons (top-symbol (car p)) (cdr p))))
                     (list-head (cdr forms) 3))))

;; A CAF k = thunk (let b = thunk (apply g [1]) in apply g [b]): its
;; own code is %t0, the inner one %t1.
(check-equal! "CAF: %t0, then the inner code, then the thunk"
              '((import (vhc runtime))
                (define main:M.k%t0
                  (lambda (%t %n)
                    (let ([b%3 (make-thunk1 main:M.k%t1 0)]) (apply1 main:M.g b%3))))
                (define main:M.k%t1 (lambda (%t %n) (apply1 main:M.g 1)))
                (define main:M.k (make-thunk1 main:M.k%t0 0)))
              (let ([b (lazy-var "b" 3)])
                (unwrapped-forms
                 (module-of
                  (list (top "k" (thunk (ir:make-let b (thunk (apply-g (list (int 1))))
                                                     (apply-g (list (use b)))))))
                  '()))))

(check-equal! "CAF with a free var: an internal error"
              "a CAF with free vars"
              (error-text
               (lambda ()
                 (unwrapped-forms
                  (module-of (list (top "k" (thunk (atom (use x))))) '())))))

;; What is a slot: f = fun [x, s, h0] (let h = fun [y, z] y in let t =
;; thunk (let p = pap h [x] in eval u = call h [x, x] in apply g [p,
;; u, s, "", io, O.g]) in atom t). s is zero-width: 0. io, O.g and
;; the str are global. h (called, and the pap's fn) and x are slots.
(let* ([h (fun-var "h" 2)]
       [y (int-var "y" 3)]
       [z (int-var "z" 4)]
       [t (lazy-var "t" 5)]
       [p (fun-var "p" 6)]
       [u (int-var "u" 7)]
       [g-args (list (use p) (use u) (use state) (ir:make-str 0) (use (top-var "io"))
                     (use imported))]
       [forms (unwrapped-forms
               (module-of
                (list io-top
                      (top "f"
                           (fun (list x state)
                                (ir:make-let
                                 h (fun (list y z) (atom (use y)))
                                 (ir:make-let
                                  t (thunk (ir:make-let
                                            p (ir:make-pap h (list (use x)))
                                            (ir:make-eval
                                             u (ir:make-call h (list (use x) (use x)))
                                             (apply-g g-args))))
                                  (atom (use t)))))))
                (list #vu8())))])
  (check-equal! "slots: x and h; no zero var, top, import or str"
                '(define main:M.f%t0
                   (lambda (%t x%0)
                     (let ([h%2 (thunk2-s2 %t)])
                       (thunk2-s2-set! %t 0)
                       (let ([p%6 (lambda (%v1) (h%2 x%0 %v1))])
                         (let ([u%7 (h%2 x%0 x%0)])
                           (apply-fn main:M.g p%6 u%7 0 main:M.%s0 main:M.io u:O.g))))))
                (list-ref forms 3))
  (check-equal! "slots: the allocation"
                '(make-thunk2 main:M.f%t0 x%0 h%2)
                (first-rhs (caddr (define-body (list-ref forms 4))))))

;; Forcing evals.
(let ([lazy1 (lazy-var "l" 5)]
      [lazy2 (lazy-var "m" 6)]
      [v (fun-var "v" 7)]
      [value (fun-var "w" 8)]
      [ext (ir:make-var (core:make-e "u" "O" "g") core:lifted #f)])
  (check-equal! "eval of a lazy atom: whnf"
                '(let ([v%7 (whnf l%5)]) v%7)
                (body-code (list lazy1)
                           (ir:make-eval v (atom (use lazy1)) (atom (use v)))))
  (check-equal! "eval of an evaluated atom: a plain let"
                '(let ([v%7 w%8]) v%7)
                (body-code (list value)
                           (ir:make-eval v (atom (use value)) (atom (use v)))))
  (check-equal! "eval of an imported atom: whnf"
                '(let ([v%7 (whnf u:O.g)]) v%7)
                (body-code (list x)
                           (ir:make-eval v (atom (use ext)) (atom (use v)))))
  (check-equal! "eval of a case: its lazy tails are forced"
                '(let ([v%7 (case x%0 [(0) (whnf l%5)] [else (whnf m%6)])]) v%7)
                (let ([alts (list (alt-default (atom (use lazy2)))
                                  (alt-lit 0 (atom (use lazy1))))])
                  (body-code (list x lazy1 lazy2)
                             (ir:make-eval v (ir:make-case (use x) alts)
                                           (atom (use v))))))
  (check-equal! "eval of a default-only case: whnf"
                '(let ([v%7 (whnf l%5)]) v%7)
                (let ([alts (list (alt-default (atom (use lazy1))))])
                  (body-code (list x lazy1)
                             (ir:make-eval v (ir:make-case (use x) alts)
                                           (atom (use v))))))
  (check-equal! "a fun body in an eval rhs: a plain tail"
                '(let ([v%7 (let ([h%2 (lambda (y%3) l%5)]) h%2)]) v%7)
                (body-code (list lazy1)
                           (ir:make-eval v (ir:make-let (fun-var "h" 2)
                                                        (fun (list y) (atom (use lazy1)))
                                                        (atom (use (fun-var "h" 2))))
                                         (atom (use v))))))

;; Recursive groups (Note [Recursive groups]).
(define (letrec-code bs body) (body-code (list x) (ir:make-letrec bs body)))

(let ([t (lazy-var "t" 2)])
  (check-equal! "letrec: t = thunk (… t …) patches itself"
                '(let* ([t%2 (make-thunk1 main:M.f%t0 0)])
                   (thunk-s1-set! t%2 t%2)
                   t%2)
                (letrec-code (list (ir:make-bind t (thunk (apply-g (list (use t))))))
                             (atom (use t)))))

(let ([t (lazy-var "t" 2)]
      [h (fun-var "h" 3)]
      [y4 (int-var "y" 4)])
  (check-equal! "letrec: a thunk and a fun: the fun is patched"
                '(let* ([t%2 (make-thunk2 main:M.f%t0 x%0 0)])
                   (letrec ([h%3 (lambda (y%4) (apply2 main:M.g t%2 y%4))])
                     (thunk2-s2-set! t%2 h%3)
                     t%2))
                (letrec-code
                 (list (ir:make-bind t (thunk (ir:make-call h (list (use x)))))
                       (ir:make-bind h (fun (list y4) (apply-g (list (use t) (use y4))))))
                 (atom (use t)))))

(let ([a (lazy-var "a" 2)]
      [b (lazy-var "b" 3)])
  (check-equal! "letrec: an earlier thunk is filled, a later one patched"
                '(let* ([a%2 (make-thunk1 main:M.f%t0 0)]
                        [b%3 (make-thunk1 main:M.f%t1 a%2)])
                   (thunk-s1-set! a%2 b%3)
                   b%3)
                (letrec-code (list (ir:make-bind a (thunk (apply-g (list (use b)))))
                                   (ir:make-bind b (thunk (apply-g (list (use a))))))
                             (atom (use b)))))

(let* ([vs (int-vars 8)]
       [t (lazy-var "t" 20)])
  (check-equal! "letrec: a thunkv slot is patched in the vector"
                '(let* ([t%20 (make-thunkv main:M.f%t0 v%1
                                           (vector v%2 v%3 v%4 v%5 v%6 v%7 v%8 0))])
                   (vector-set! (thunkv-fvs t%20) 7 t%20)
                   t%20)
                (body-code vs
                           (ir:make-letrec
                            (list (ir:make-bind t
                                                (thunk (apply-g (map use (cons t vs))))))
                            (atom (use t))))))

;;; Joins and values (Note [Joins and values])

(define j9 (core:make-l "j" 9))
(define p10 (int-var "p" 10))
(define p11 (int-var "p" 11))
(define s10 (zero-var "s" 10))
(define q10 (lazy-var "q" 10))
(define z5 (lazy-var "z" 5))

;; The body of f = fun [x] e.
(define (x-body e) (body-code (list x) e))

(check-equal! "join: a let of a lambda, a jump a call"
              '(let ([j%9 (lambda (p%10) p%10)]) (j%9 x%0))
              (x-body (ir:make-join j9 (list p10) (atom (use p10))
                                    (ir:make-jump j9 (list (use x))))))
(check-equal! "join: 0-ary"
              '(let ([j%9 (lambda () 1)]) (j%9))
              (x-body (ir:make-join j9 '() (atom (int 1)) (ir:make-jump j9 '()))))
(check-equal! "join: a zero param goes, and its jump arg"
              '(let ([j%9 (lambda (p%11) p%11)]) (j%9 x%0))
              (x-body (ir:make-join j9 (list s10 p11) (atom (use p11))
                                    (ir:make-jump j9 (list ir:void (use x))))))
(check-equal! "join: all zero params go"
              '(let ([j%9 (lambda () 1)]) (j%9))
              (x-body (ir:make-join j9 (list s10) (atom (int 1))
                                    (ir:make-jump j9 (list (use state))))))
(check-equal! "join: void in a lifted param stays, as 0 (by the label's reps)"
              '(let ([j%9 (lambda (q%10) 1)]) (j%9 0))
              (x-body (ir:make-join j9 (list q10) (atom (int 1))
                                    (ir:make-jump j9 (list ir:void)))))
(check-equal! "joinrec: a letrec of lambdas"
              '(letrec ([go%9 (lambda (n%10) (go%9 n%10))] [k%11 (lambda () (go%9 x%0))])
                 (k%11))
              (let ([go (core:make-l "go" 9)]
                    [k (core:make-l "k" 11)]
                    [n (int-var "n" 10)])
                (x-body (ir:make-joinrec
                         (list (ir:make-jbind go (list n)
                                              (ir:make-jump go (list (use n))))
                               (ir:make-jbind k '() (ir:make-jump go (list (use x)))))
                         (ir:make-jump k '())))))
(let ([r (fun-var "r" 12)])
  (check-equal! "join in an eval rhs: its rhs has a forcing tail"
                '(let ([r%12 (let ([j%9 (lambda () (whnf z%5))]) (j%9))]) r%12)
                (body-code (list z5)
                           (ir:make-eval r (ir:make-join j9 '() (atom (use z5))
                                                         (ir:make-jump j9 '()))
                                         (atom (use r))))))

(check-equal! "values: zero atoms go; none is 0, one is plain, more is values"
              '(0 x%0 (values x%0 5))
              (map (lambda (as) (body-code (list x state) (ir:make-values as)))
                   (list (list ir:void (use state))
                         (list (use state) (use x))
                         (list (use x) ir:void (int 5)))))

(define a14 (int-var "a" 14))
(define b15 (int-var "b" 15))

(check-equal! "let-values: no non-zero binder is a let of %u"
              '(let ([%u (main:M.io 0)]) x%0)
              (x-body (ir:make-let-values (list (zero-var "s" 13))
                                          (ir:make-call (top-var "io") (list ir:void))
                                          (atom (use x)))))
(check-equal! "let-values: one non-zero binder is a let"
              '(let ([a%14 x%0]) a%14)
              (x-body (ir:make-let-values (list (zero-var "s" 13) a14)
                                          (ir:make-values (list ir:void (use x)))
                                          (atom (use a14)))))
(check-equal! "let-values: two are Chez's let-values"
              '(let-values ([(a%14 b%15) (values x%0 7)]) b%15)
              (x-body (ir:make-let-values (list a14 b15)
                                          (ir:make-values (list (use x) (int 7)))
                                          (atom (use b15)))))
(let ([r (fun-var "r" 12)]
      [q (lazy-var "q" 13)])
  (check-equal! "let-values: the rhs has a plain tail, even in an eval rhs"
                '(let ([r%12 (let ([q%13 z%5]) (whnf q%13))]) r%12)
                (body-code (list z5)
                           (ir:make-eval r (ir:make-let-values (list q) (atom (use z5))
                                                               (atom (use q)))
                                         (atom (use r))))))

;;; Data (Note [Data] and Note [Write-back])

(define (ty occ) (core:make-tcon (top-name occ) '()))
(define (lazy-arg rep) (core:make-reparg (ty "X") rep #f))
(define (strict-arg rep) (core:make-reparg (ty "X") rep #t))
(define (con-of name tag args) (core:make-con name tag '() '() '() (ty "T") name args #f))
(define (data-of name cons) (core:make-data name '() (ty "K") cons))

;; Own types: Color (enum), Opt (Maybe-like), Mix (3 cons, 2 records,
;; a strict field), One (one record con), Wide (a record with zero,
;; tuple and sum leaves, and a tag con with a zero field), Box (a box).
(define red (con-of (top-name "Red") 1 '()))
(define green (con-of (top-name "Green") 2 '()))
(define blue (con-of (top-name "Blue") 3 '()))
(define none-con (con-of (top-name "None") 1 '()))
(define some-con (con-of (top-name "Some") 2 (list (lazy-arg core:lifted))))
(define m0 (con-of (top-name "M0") 1 '()))
(define m1 (con-of (top-name "M1") 2 (list (strict-arg core:lifted))))
(define m2
  (con-of (top-name "M2") 3 (list (lazy-arg core:lifted) (lazy-arg core:lifted))))
(define mk-one
  (con-of (top-name "MkOne") 1 (list (lazy-arg core:lifted) (lazy-arg core:int))))
(define w-con
  (con-of (top-name "W") 1
          (list (lazy-arg core:lifted) (lazy-arg core:zero)
                (lazy-arg (core:make-tuple (list core:int core:zero core:lifted)))
                (lazy-arg (core:make-sum (list core:word core:lifted))))))
(define z-con (con-of (top-name "Z") 2 (list (lazy-arg core:zero))))
(define mk-box (con-of (top-name "MkBox") 1 (list (lazy-arg core:int))))
(define mk-pt
  (con-of (top-name "MkPt") 1 (list (strict-arg core:lifted) (lazy-arg core:lifted))))

(define own-decls
  (list (data-of (top-name "Color") (list red green blue))
        (data-of (top-name "Opt") (list none-con some-con))
        (data-of (top-name "Mix") (list m0 m1 m2))
        (data-of (top-name "One") (list mk-one))
        (data-of (top-name "Wide") (list w-con z-con))
        (data-of (top-name "Box") (list mk-box))
        (data-of (top-name "Pt") (list mk-pt))))

;; List, imported (its decl as an extdecl gives).
(define (types-name occ) (core:make-e "ghc-internal" "GHC.Internal.Types" occ))
(define nil-con (con-of (types-name "[]") 1 '()))
(define cons-con
  (con-of (types-name ":") 2 (list (lazy-arg core:lifted) (lazy-arg core:lifted))))
(define list-imports
  (tycons->imports
   (named-tycons (list (data-of (types-name "List") (list nil-con cons-con))))))

;; The rtd form of the con c with n fields.
(define (rtd c n) `(%rtd ,(con-uid c) ,(rtd-symbol (core:con-name c)) ,n))

;; The unwrapped forms of a module of the own types and the tops.
(define (data-forms tops)
  (unwrap (module->forms (ir:make-module "main" "M" 1 '() own-decls tops '() '() '())
                         list-imports runtime-names)))

;; The body of f = fun params body, with the own types.
(define (data-body params body)
  (caddr (caddr (find (lambda (f) (eq? (cadr f) 'main:M.f))
                      (cdr (data-forms (list (top "f" (fun params body)))))))))

(check-equal! "data: rtd defines and tag tables, fixnum-only and box types skipped"
              `((import (vhc runtime))
                (define main:M.Some%rtd ,(rtd some-con 1))
                (register-tag-table! 'main:M.Opt
                                     (list (cons 0 0) (cons ,(rtd some-con 1) 1)))
                (define main:M.M1%rtd ,(rtd m1 1))
                (define main:M.M2%rtd ,(rtd m2 2))
                (register-tag-table! 'main:M.Mix
                                     (list (cons 0 0) (cons ,(rtd m1 1) 1)
                                           (cons ,(rtd m2 2) 2)))
                (define main:M.MkOne%rtd ,(rtd mk-one 2))
                (register-tag-table! 'main:M.One (list (cons ,(rtd mk-one 2) 0)))
                (define main:M.W%rtd ,(rtd w-con 5))
                (register-tag-table! 'main:M.Wide
                                     (list (cons ,(rtd w-con 5) 0) (cons 1 1)))
                (define main:M.MkPt%rtd ,(rtd mk-pt 2))
                (register-tag-table! 'main:M.Pt (list (cons ,(rtd mk-pt 2) 0))))
              (data-forms '()))

(define a1 (lazy-var "a" 1))
(define n2 (int-var "n" 2))
(define s3 (fun-var "s" 3))

;; let c = con name as in c, in f = fun [a, n].
(define (con-code name as)
  (let ([c (fun-var "c" 9)])
    (data-body (list a1 n2) (ir:make-let c (ir:make-con name as) (atom (use c))))))

(check-equal! "con: a tag con drops its zero atom"
              '(let ([c%9 1]) c%9)
              (con-code (top-name "Z") (list ir:void)))
(check-equal! "con: a record stores the non-zero leaves, a void slot is 0"
              `(let ([c%9 ((record-constructor ,(rtd w-con 5)) a%1 n%2 a%1 0 a%1)]) c%9)
              (con-code (top-name "W")
                        (list (use a1) ir:void (use n2) ir:void (use a1) ir:void
                              (use a1))))
(check-equal! "con: a box is its field"
              '(let ([c%9 n%2]) c%9)
              (con-code (top-name "MkBox") (list (use n2))))
(check-equal! "con: (:) is cons, [] is '()"
              '((let ([c%9 (cons a%1 a%1)]) c%9) (let ([c%9 '()]) c%9))
              (list (con-code (types-name ":") (list (use a1) (use a1)))
                    (con-code (types-name "[]") '())))

(define (alt-con name bs rhs) (ir:make-alt (core:make-acon name) bs rhs))

;; case s of alts, in f = fun [a, n, s].
(define (con-case alts) (data-body (list a1 n2 s3) (ir:make-case (use s3) alts)))

(define x4 (lazy-var "x" 4))
(define y5 (lazy-var "y" 5))
(define v6 (fun-var "v" 6))

(check-equal! "case: an enum covered is a fixnum case, the last alt the else"
              '(case s%3 [(0) 1] [(1) 2] [else 3])
              (con-case (list (alt-con (top-name "Red") '() (atom (int 1)))
                              (alt-con (top-name "Green") '() (atom (int 2)))
                              (alt-con (top-name "Blue") '() (atom (int 3))))))
(check-equal! "case: an enum with a default"
              '(case s%3 [(1) 2] [else 0])
              (con-case (list (alt-default (atom (int 0)))
                              (alt-con (top-name "Green") '() (atom (int 2))))))
(check-equal! "case: no default, not covered: unreachable"
              '(case s%3 [(0) 1] [else (error 'vhc "unreachable")])
              (con-case (list (alt-con (top-name "Red") '() (atom (int 1))))))
(check-equal! "case: Maybe-like: fixnum?, then the one record with no test"
              `(if (fixnum? s%3)
                   0
                   (let ([x%4 ((record-accessor ,(rtd some-con 1) 0) s%3)]) x%4))
              (con-case (list (alt-con (top-name "None") '() (atom (int 0)))
                              (alt-con (top-name "Some") (list x4) (atom (use x4))))))
(check-equal! "case: 3 cons, 2 records: an rtd chain"
              `(if (fixnum? s%3)
                   0
                   (let ([%r (record-rtd s%3)])
                     (cond
                       [(eq? %r ,(rtd m1 1))
                        (let ([v%6 ((record-accessor ,(rtd m1 1) 0) s%3)]) 1)]
                       [else
                        (let ([x%4 ((record-accessor ,(rtd m2 2) 0) s%3)]
                              [y%5 ((record-accessor ,(rtd m2 2) 1) s%3)])
                          2)])))
              (con-case (list (alt-con (top-name "M0") '() (atom (int 0)))
                              (alt-con (top-name "M1") (list v6) (atom (int 1)))
                              (alt-con (top-name "M2") (list x4 y5) (atom (int 2))))))
(check-equal! "case: both parts need the default: bound once as %d"
              `(let ([%d (lambda () 9)])
                 (if (fixnum? s%3)
                     (%d)
                     (let ([%r (record-rtd s%3)])
                       (cond
                         [(eq? %r ,(rtd m2 2))
                          (let ([x%4 ((record-accessor ,(rtd m2 2) 0) s%3)]
                                [y%5 ((record-accessor ,(rtd m2 2) 1) s%3)])
                            2)]
                         [else (%d)]))))
              (con-case (list (alt-default (atom (int 9)))
                              (alt-con (top-name "M2") (list x4 y5) (atom (int 2))))))
(check-equal! "case: one part needs the default: no %d"
              '(if (fixnum? s%3) 0 9)
              (con-case (list (alt-default (atom (int 9)))
                              (alt-con (top-name "M0") '() (atom (int 0))))))
(check-equal! "case: one record con: no test"
              `(let ([x%4 ((record-accessor ,(rtd mk-one 2) 0) s%3)]
                     [n%7 ((record-accessor ,(rtd mk-one 2) 1) s%3)])
                 n%7)
              (con-case (list (alt-con (top-name "MkOne") (list x4 (int-var "n" 7))
                                       (atom (use (int-var "n" 7)))))))
(check-equal! "case: zero binders are not bound"
              `(if (fixnum? s%3)
                   0
                   (let ([p%10 ((record-accessor ,(rtd w-con 5) 0) s%3)]
                         [q%12 ((record-accessor ,(rtd w-con 5) 1) s%3)]
                         [r%14 ((record-accessor ,(rtd w-con 5) 2) s%3)]
                         [t%15 ((record-accessor ,(rtd w-con 5) 3) s%3)]
                         [u%16 ((record-accessor ,(rtd w-con 5) 4) s%3)])
                     q%12))
              (con-case (list (alt-con (top-name "Z") (list (zero-var "z" 20))
                                       (atom (int 0)))
                              (alt-con (top-name "W")
                                       (list (lazy-var "p" 10) (zero-var "z" 11)
                                             (int-var "q" 12) (zero-var "z" 13)
                                             (lazy-var "r" 14)
                                             (local-var "t" 15 core:word #t)
                                             (lazy-var "u" 16))
                                       (atom (use (int-var "q" 12)))))))
(check-equal! "case: List is pair?"
              '(if (pair? s%3) (let ([x%4 (car s%3)] [y%5 (cdr s%3)]) 1) 0)
              (con-case (list (alt-con (types-name "[]") '() (atom (int 0)))
                              (alt-con (types-name ":") (list x4 y5) (atom (int 1))))))
(check-equal! "case: List, a default for []"
              '(if (pair? s%3) (let ([x%4 (car s%3)] [y%5 (cdr s%3)]) 1) 9)
              (con-case (list (alt-default (atom (int 9)))
                              (alt-con (types-name ":") (list x4 y5) (atom (int 1))))))

;; Write-back, on Pt: MkPt v x, v strict.
(define r8 (fun-var "r" 8))
(define pt (rtd mk-pt 2))

;; The write-back of the binder b, with the store store.
(define (write-back b store)
  `(if (thunk? ,b) (let ([%w (force-thunk ,b)]) ,store %w) ,b))

;; The alts of case s of MkPt v x -> rhs, and its code.
(define (pt-alts rhs) (list (alt-con (top-name "MkPt") (list v6 x4) rhs)))
(define (pt-case rhs) (con-case (pt-alts rhs)))

;; The binds of the MkPt alt.
(define pt-binds
  `([v%6 ((record-accessor ,pt 0) s%3)] [x%4 ((record-accessor ,pt 1) s%3)]))

(check-equal! "write-back: eval of a lazy record field"
              `(let ,pt-binds
                 (let ([r%8 ,(write-back 'x%4 `((record-mutator ,pt 1) s%3 %w))]) r%8))
              (pt-case (ir:make-eval r8 (atom (use x4)) (atom (use r8)))))
(check-equal! "write-back: none for a strict binder"
              `(let ,pt-binds (let ([r%8 v%6]) r%8))
              (pt-case (ir:make-eval r8 (atom (use v6)) (atom (use r8)))))
(check-equal! "write-back: the forcing tail of a bigger rhs"
              `(let ,pt-binds
                 (let ([r%8 ,(write-back 'x%4 `((record-mutator ,pt 1) s%3 %w))]) r%8))
              (pt-case (ir:make-eval r8
                                     (ir:make-case (use n2)
                                                   (list (alt-default (atom (use x4)))))
                                     (atom (use r8)))))
(check-equal! "write-back: a list tail is set-cdr!"
              `(if (pair? s%3)
                   (let ([x%4 (car s%3)] [y%5 (cdr s%3)])
                     (let ([r%8 ,(write-back 'y%5 '(set-cdr! s%3 %w))]) r%8))
                   0)
              (con-case (list (alt-con (types-name "[]") '() (atom (int 0)))
                              (alt-con (types-name ":") (list x4 y5)
                                       (ir:make-eval r8 (atom (use y5))
                                                     (atom (use r8)))))))

(let ([t (lazy-var "t" 7)]
      [h (fun-var "h" 7)])
  (check-equal! "write-back: none in a nested thunk"
                '(define main:M.f%t0 (lambda (%t x%4) (let ([r%8 (whnf x%4)]) r%8)))
                (find (lambda (f) (eq? (cadr f) 'main:M.f%t0))
                      (data-forms
                       (list (top "f" (fun (list s3)
                                           (ir:make-case
                                            (use s3)
                                            (pt-alts
                                             (ir:make-let
                                              t (thunk (ir:make-eval r8 (atom (use x4))
                                                                     (atom (use r8))))
                                              (atom (use t)))))))))))
  (check-equal! "write-back: none in a local fun"
                `(let ,pt-binds
                   (let ([h%7 (lambda (n%2) (let ([r%8 (whnf x%4)]) r%8))]) h%7))
                (pt-case (ir:make-let h (fun (list n2) (ir:make-eval r8 (atom (use x4))
                                                                     (atom (use r8))))
                                      (atom (use h))))))

;; Joins and let-values rhss keep the table (Note [Joins and values]).
(let* ([j (core:make-l "j" 7)]
       [q (lazy-var "q" 9)]
       [force-x (ir:make-eval r8 (atom (use x4)) (atom (use r8)))]
       [force-x-code `(let ([r%8 ,(write-back 'x%4 `((record-mutator ,pt 1) s%3 %w))])
                        r%8)])
  (check-equal! "write-back: kept in a join rhs"
                `(let ,pt-binds (let ([j%7 (lambda () ,force-x-code)]) (j%7)))
                (pt-case (ir:make-join j '() force-x (ir:make-jump j '()))))
  (check-equal! "write-back: kept in a joinrec rhs and a let-values rhs"
                `(let ,pt-binds
                   (letrec ([j%7 (lambda () (let ([q%9 ,force-x-code]) (j%7)))]) (j%7)))
                (pt-case (ir:make-joinrec
                          (list (ir:make-jbind j '()
                                               (ir:make-let-values (list q) force-x
                                                                   (ir:make-jump j '()))))
                          (ir:make-jump j '())))))

;; Cons in recursive groups (Note [Recursive groups]).
(let ([b (fun-var "b" 5)]
      [xs (fun-var "xs" 6)])
  (check-equal! "letrec: xs = b : xs, a cons patched with set-cdr!"
                '(let* ([b%5 n%2] [xs%6 (cons b%5 0)]) (set-cdr! xs%6 xs%6) xs%6)
                (data-body (list n2)
                           (ir:make-letrec
                            (list (ir:make-bind b (ir:make-con (top-name "MkBox")
                                                               (list (use n2))))
                                  (ir:make-bind xs (ir:make-con (types-name ":")
                                                                (list (use b) (use xs)))))
                            (atom (use xs))))))
(let ([o (fun-var "o" 5)])
  (check-equal! "letrec: a record patched with its mutator"
                `(let* ([o%5 ((record-constructor ,(rtd mk-one 2)) 0 n%2)])
                   ((record-mutator ,(rtd mk-one 2) 0) o%5 o%5)
                   o%5)
                (data-body (list n2)
                           (ir:make-letrec
                            (list (ir:make-bind o (ir:make-con (top-name "MkOne")
                                                               (list (use o) (use n2)))))
                            (atom (use o))))))
(let ([v (fun-var "v" 5)]
      [h (fun-var "h" 6)]
      [k (int-var "k" 7)])
  (check-equal! "letrec: a strict field holding a later group fun: 0, then patched"
                `(let* ([v%5 ((record-constructor ,(rtd m1 1)) 0)])
                   (letrec ([h%6 (lambda (k%7) v%5)])
                     ((record-mutator ,(rtd m1 1) 0) v%5 h%6)
                     v%5))
                (data-body (list n2)
                           (ir:make-letrec
                            (list (ir:make-bind v (ir:make-con (top-name "M1")
                                                               (list (use h))))
                                  (ir:make-bind h (fun (list k) (atom (use v)))))
                            (atom (use v))))))

;;; Static cons (Note [Static cons])

;; The forms after the type defines, for a module with the own types
;; and the tops.
(define (static-forms tops)
  (list-tail (data-forms tops) (length (data-forms '()))))

(define (con-top occ name as) (top occ (ir:make-con name as)))
(define (top-use occ) (use (top-var occ)))
(define some-rtd (rtd some-con 1))

(check-equal! "static: other tops first, then cons along strict fields, then patches"
              `((define main:M.f (lambda (x%0) x%0))
                (define main:M.q ((record-constructor ,some-rtd) 0))
                (define main:M.p ((record-constructor ,pt) main:M.q 0))
                (define main:M.r 0)
                ((record-mutator ,some-rtd 0) main:M.q main:M.r)
                ((record-mutator ,pt 1) main:M.p main:M.r))
              (static-forms
               (list (con-top "p" (top-name "MkPt") (list (top-use "q") (top-use "r")))
                     (top "f" (fun (list x) (atom (use x))))
                     (con-top "q" (top-name "Some") (list (top-use "r")))
                     (con-top "r" (top-name "Red") '()))))
(check-equal! "static: xs = one : xs, a self-cycle"
              '((define main:M.xs (cons 0 0))
                (define main:M.one 1)
                (set-car! main:M.xs main:M.one)
                (set-cdr! main:M.xs main:M.xs))
              (static-forms
               (list (con-top "xs" (types-name ":") (list (top-use "one") (top-use "xs")))
                     (con-top "one" (top-name "MkBox") (list (int 1))))))
(check-equal! "static: a pap reads a later con when called, no patch"
              `((define main:M.g (lambda (x%0 n%2) x%0))
                (define main:M.pg (lambda (%v1) (main:M.g main:M.c %v1)))
                (define main:M.c ((record-constructor ,some-rtd) main:M.pg)))
              (static-forms
               (list (top "g" (fun (list x n2) (atom (use x))))
                     (top "pg" (ir:make-pap (top-var "g") (list (top-use "c"))))
                     (con-top "c" (top-name "Some") (list (top-use "pg"))))))
(check-equal! "static: a strict cycle is an internal error"
              "static cycle through strict fields"
              (error-text
               (lambda ()
                 (static-forms
                  (list (con-top "a" (top-name "MkPt") (list (top-use "b") (int 0)))
                        (con-top "b" (top-name "MkPt") (list (top-use "a") (int 0))))))))

;;; funs.vcore, compiled and loaded here

(define funs-path "tests/codegen/funs.vcore")

(define funs-vcore
  (let-values ([(v diags) (read-core-file funs-path)])
    (check-equal! "funs: reads" '() (map diag->line diags))
    (unless v (error 'funs-vcore "does not read"))
    v))

(define funs-ir (lower-with-stubs funs-vcore))

(check-equal! "funs: IR lint" '()
              (map lint-problem->string
                   (lint-ir (lint-env-with-stubs funs-vcore) funs-ir)))

(define funs-forms (module->forms funs-ir (stub-imports funs-vcore) runtime-names))

(check-equal! "funs: import first" '(import (vhc runtime)) (car funs-forms))
(check-equal! "funs: then the let-syntax of %rtd" '(let-syntax %rtd)
              (list (car (cadr funs-forms)) (car (car (cadr (cadr funs-forms))))))

;; The define of main:Funs.occ in the forms.
(define (define-of occ)
  (let ([sym (string->symbol (string-append "main:Funs." occ))])
    (find (lambda (f) (and (eq? (car f) 'define) (eq? (cadr f) sym)))
          (unwrap funs-forms))))

(check-equal! "funs: io keeps its dummy" '(define main:Funs.io (lambda (s%0) 42))
              (define-of "io"))
(check-equal! "funs: callIo passes 0"
              '(define main:Funs.callIo (lambda (u%0) (main:Funs.io 0)))
              (define-of "callIo"))
(check! "funs: withSt's h drops s"
        (contains? (format "~s" (define-of "withSt")) "(h%1 x%0)"))
(check-equal! "funs: over applies with apply1"
              '(define main:Funs.over
                 (lambda (a%0 b%1) (let ([r%2 (main:Funs.mk a%0)]) (apply1 r%2 b%1))))
              (define-of "over"))
(check-equal! "funs: hello is an alias" '(define main:Funs.hello main:Funs.%s1)
              (define-of "hello"))

;; Compiles forms into path as vhc-backend does.
(define (compile-forms! forms path level)
  (parameterize ([optimize-level level]
                 [generate-inspector-information #f]
                 [generate-procedure-source-information #f])
    (let ([p (open-file-output-port path (file-options no-fail))])
      (compile-to-port forms p)
      (close-port p))))

(define (value-of occ)
  (top-level-value (string->symbol (string-append "main:Funs." occ))))

;; The bytes at addr up to and with the NUL.
(define (c-bytes addr)
  (let loop ([i 0] [acc '()])
    (let ([b (foreign-ref 'unsigned-8 addr i)])
      (if (= b 0) (reverse (cons b acc)) (loop (+ i 1) (cons b acc))))))

;; Loads the .so at path and calls its tops. name says which.
(define (check-funs! name path)
  (load path)
  (let ([t (lambda (what) (string-append name ": " what))])
    (check-equal! (t "plus") 5 ((value-of "plus") 2 3))
    (check-equal! (t "times") 42 ((value-of "times") 6 7))
    (check-equal! (t "fact 5") 120 ((value-of "fact") 5))
    (check-equal! (t "fact 0") 1 ((value-of "fact") 0))
    (check-equal! (t "over (apply1)") 7 ((value-of "over") 3 4))
    (check-equal! (t "over2 (apply2)") 7 ((value-of "over2") 1 2 3))
    (check-equal! (t "inc (pap)") 42 ((value-of "inc") 41))
    (check-equal! (t "io") 42 ((value-of "io") 0))
    (check-equal! (t "apply1 io") 42 (apply1 (value-of "io") 0))
    (check-equal! (t "callIo") 42 ((value-of "callIo") 9))
    (check-equal! (t "withSt") 12 ((value-of "withSt") 5))
    (check-equal! (t "greet: the str's bytes") '(104 105 0)
                  (c-bytes ((value-of "greet") 0)))
    (check-equal! (t "hello: the string top's bytes") '(104 101 121 0)
                  (c-bytes (value-of "hello")))
    (check-equal! (t "tenth") 0.1 ((value-of "tenth") 0))))

(define so3 (string-append work "/Funs-3.so"))
(define so2 (string-append work "/Funs-2.so"))

;; Does reading an unbound variable raise? At level 2 only: level 3 is
;; unchecked (§9.1). other reads main:Other.msg, never defined.
(define (unbound-checked?)
  (guard (c [#t #t])
    ((value-of "other") 0)
    #f))

(compile-forms! funs-forms so3 3)
(check-funs! "level 3" so3)
(check! "level 3: an unbound variable is not checked" (not (unbound-checked?)))
(compile-forms! funs-forms so2 2)
(check-funs! "level 2" so2)
(check! "level 2: an unbound variable raises" (unbound-checked?))

;; Code with a dropped State# param passed on, compiled at level 2: a
;; free name would raise "not bound" there.
(let* ([so (string-append work "/M-2.so")]
       [h (fun-var "h" 2)]
       [caller (lambda (occ body)
                 (top occ (fun (list x)
                               (ir:make-let h (passes-state body)
                                            (ir:make-call h (list ir:void (use x)))))))])
  (compile-forms!
   (module->forms
    (module-of (list io-top
                     (caller "toTop" pass-to-top)
                     (caller "toApply" pass-to-apply)
                     (caller "tail" (atom (use state4))))
               '())
    (tycons->imports '())
    runtime-names)
   so 2)
  (load so)
  (check-equal! "level 2: dropped param passed on"
                '(42 42 0)
                (map (lambda (occ)
                       (let ([sym (string->symbol (string-append "main:M." occ))])
                         ((top-level-value sym) 1)))
                     '("toTop" "toApply" "tail"))))

;; let-values with no non-zero binder is a let of %u: one value runs,
;; and at level 2 two values raise (begin would let them pass).
(let* ([so (string-append work "/LV-2.so")]
       [y (int-var "y" 1)]
       [sv (zero-var "s" 2)]
       [drop-result (lambda (f)
                      (fun (list x)
                           (ir:make-let-values (list sv)
                                               (ir:make-call (top-var f) (list (use x)))
                                               (atom (use x)))))])
  (compile-forms!
   (module->forms
    (module-of (list (top "one" (fun (list y) (atom (use y))))
                     (top "two" (fun (list y) (ir:make-values (list (use y) (use y)))))
                     (top "useOne" (drop-result "one"))
                     (top "useTwo" (drop-result "two")))
               '())
    (tycons->imports '())
    runtime-names)
   so 2)
  (load so)
  (check-equal! "level 2: let-values of one value into %u" 5
                ((top-level-value 'main:M.useOne) 5))
  (check! "level 2: let-values of two values into %u raises"
          (guard (c [#t #t])
            ((top-level-value 'main:M.useTwo) 5)
            #f)))

;;; Slot clearing (§8.2)

;; clear = fun [k, big] (let t = thunk (eval n = sizeofByteArray# big
;; in apply k [n]) in eval r = t in r). big is slot 2 of t. While k
;; runs, t is under evaluation and big is dead: only the slot could
;; keep it.
(define clear-forms
  (let ([k (fun-var "k" 0)]
        [big (local-var "big" 1 core:unlifted #t)]
        [n (int-var "n" 2)]
        [t (lazy-var "t" 3)]
        [r (fun-var "r" 4)])
    (define size
      (ir:make-prim (ir:make-primop "sizeofByteArray#") (list (use big)) ir:no_effect #f))
    (module->forms
     (module-of
      (list (top "clear"
                 (fun (list k big)
                      (ir:make-let
                       t (thunk (ir:make-eval n size (ir:make-apply k (list (use n)))))
                       (ir:make-eval r (atom (use t)) (atom (use r)))))))
      '())
     (tycons->imports '())
     runtime-names)))

;; The forms with every datum that starts with sym taken out.
(define (drop-forms sym d)
  (if (pair? d)
      (map (lambda (x) (drop-forms sym x))
           (filter (lambda (x) (not (and (pair? x) (eq? (car x) sym)))) d))
      d))

(define big-size (* 32 1024 1024))

;; Calls clear on the bytevector in holder, which then lets go of it:
;; a tail call, so this frame keeps nothing.
(define (call-clear k holder)
  (let ([bv (unbox holder)])
    (set-box! holder #f)
    ((top-level-value 'main:M.clear) k bv)))

;; Runs the clear of the .so at path. Gives (n gone? drop): what k got,
;; whether the bytevector was collected while k ran, and by how many
;; bytes the heap shrank.
(define (clear-run path)
  (load path)
  (let* ([holder (box (make-bytevector big-size 0))]
         [wp (weak-cons (unbox holder) #f)]
         [before (begin (collect (collect-maximum-generation)) (bytes-allocated))]
         [seen '()])
    (call-clear (lambda (n)
                  (collect (collect-maximum-generation))
                  (set! seen (list n (bwp-object? (car wp)) (- before (bytes-allocated))))
                  0)
                holder)
    seen))

(let ([so (string-append work "/Clear.so")]
      [kept-so (string-append work "/Clear-kept.so")])
  (check! "clear: the code clears s2"
          (contains? (format "~s" clear-forms) "(thunk2-s2-set! %t 0)"))
  (compile-forms! clear-forms so 3)
  (compile-forms! (drop-forms 'thunk2-s2-set! clear-forms) kept-so 3)
  (let ([r (clear-run so)])
    (check-equal! "clear: k gets the size" big-size (car r))
    (check! "clear: the bytevector is gone while k runs" (cadr r))
    (check! "clear: the heap shrank by more than half of it"
            (> (caddr r) (quotient big-size 2))))
  ;; The negative control: with no clear, the slot keeps it.
  (let ([r (clear-run kept-so)])
    (check-equal! "clear, no clear: k gets the size" big-size (car r))
    (check! "clear, no clear: the bytevector stays" (not (cadr r)))))

;;; Every fixture codegen can do so far: compiles at level 2 and loads

;; The local symbols in form that no enclosing lambda, let, let*,
;; letrec or let-values binds. A missed free var would be one:
;; unbound, which only level 2 checks.
(define (unbound-locals form)
  (define (walk d env)
    (cond
      [(symbol? d) (if (and (decode-local d) (not (memq d env))) (list d) '())]
      [(not (pair? d)) '()]
      [(eq? (car d) 'quote) '()]
      [(eq? (car d) 'lambda) (walk-all (cddr d) (append (cadr d) env))]
      [(memq (car d) '(let letrec))
       (let* ([names (map car (cadr d))]
              [inner (append names env)])
         (append (walk-all (map cadr (cadr d)) (if (eq? (car d) 'let) env inner))
                 (walk-all (cddr d) inner)))]
      [(eq? (car d) 'let-values)
       (append (walk-all (map cadr (cadr d)) env)
               (walk-all (cddr d) (append (apply append (map car (cadr d))) env)))]
      [(eq? (car d) 'let*)
       (let loop ([bs (cadr d)] [env env] [acc '()])
         (if (null? bs)
             (append acc (walk-all (cddr d) env))
             (loop (cdr bs) (cons (caar bs) env) (append acc (walk (cadar bs) env)))))]
      [else (walk-all d env)]))
  (define (walk-all ds env)
    (if (pair? ds) (append (walk (car ds) env) (walk-all (cdr ds) env)) '()))
  (walk form '()))

(check-equal! "unbound-locals finds one" '(y%9)
              (unbound-locals '(define a (lambda (x%1) (let ([z%2 x%1]) (z%2 y%9))))))
(check-equal! "unbound-locals: let-values binds in its body only" '(b%2)
              (unbound-locals '(let-values ([(a%1 b%2) (values b%2 0)]) (a%1 b%2))))

;; The forms of the .vcore at path, its IR linted first.
(define (lowered-forms path)
  (let-values ([(v diags) (read-core-file path)])
    (unless v (error 'lowered-forms "does not read" path))
    (let ([ir (lower-with-stubs v)])
      (check-equal! (string-append path ": IR lint") '()
                    (map lint-problem->string (lint-ir (lint-env-with-stubs v) ir)))
      (module->forms ir (stub-imports v) runtime-names))))

(for-each
 (lambda (path)
   (let* ([forms (lowered-forms path)]
          [so (string-append work "/smoke-" (path-root (path-last path)) ".so")])
     (check-equal! (string-append path ": no unbound local") '()
                   (fold-right (lambda (f acc) (append (unbound-locals f) acc))
                               '()
                               forms))
     (compile-forms! forms so 2)
     (load so)
     (check! (string-append path ": loads at level 2") #t)))
 '("tests/lower/anf.vcore" "tests/lower/bindings.vcore" "tests/lower/box.vcore"
   "tests/lower/calls.vcore" "tests/lower/case.vcore" "tests/lower/cons.vcore"
   "tests/lower/decls.vcore" "tests/lower/erasure.vcore" "tests/lower/gadt.vcore"
   "tests/lower/joins.vcore" "tests/lower/letrec.vcore" "tests/lower/list.vcore"
   "tests/lower/magic.vcore" "tests/lower/prims.vcore" "tests/lower/reps.vcore"
   "tests/lower/statics.vcore" "tests/lower/strings.vcore" "tests/lower/sums.vcore"
   "tests/lower/tail.vcore" "tests/lower/tuples.vcore" "tests/lower/unary.vcore"
   "tests/core/sexp/pass/decls.vcore"
   "tests/lower/foreign.vcore"
   "tests/codegen/thunks.vcore" "tests/codegen/datalib.vcore" "tests/codegen/data.vcore"
   "tests/codegen/tuples.vcore" "tests/codegen/foreign.vcore"))

;;; thunks.vcore, compiled and loaded here

(define thunks-path "tests/codegen/thunks.vcore")
(define thunks-forms (lowered-forms thunks-path))

(define (thunks-value occ)
  (top-level-value (string->symbol (string-append "main:Thunks." occ))))

;; The message of the panic (not a Haskell exception) run raises, or
;; #f.
(define (panic-of run)
  (guard (c [(and (haskell-panic? c) (not (haskell-exception? c)))
             (haskell-panic-message c)])
    (run)
    #f))

;; The payload of the Haskell exception that (run) raises, or #f.
;; Then the update-list head goes back to what it was: a catch outside
;; every thunk leaves it at the raising thunk (docs/runtime.md).
(define (payload-of run)
  (let* ([saved (update-list-head)]
         [p (guard (c [(haskell-exception? c) (haskell-exception-payload c)])
              (run)
              #f)])
    (set-update-list-head! saved)
    p))

;; How many times main:Probe.tick ran.
(define ticks 0)

;; Loads the .so at path and calls its tops. name says which.
(define (check-thunks! name path)
  (define (t what) (string-append name ": " what))
  (set! ticks 0)
  (define-top-level-value 'main:Probe.tick
    (lambda (s)
      (set! ticks (+ ticks 1))
      (lambda (n) (+ n 100))))
  (load path)
  (let ([bv (make-bytevector 8 0)])
    (check-equal! (t "bump: (7 + 1) + (7 + 2)") 17 ((thunks-value "bump") bv bv))
    (check-equal! (t "bump: the write ran once") 1 (bytevector-s64-native-ref bv 0)))
  (check-equal! (t "cafF: not forced at load") 'unevaluated
                (thunk-state (thunks-value "cafF")))
  (check-equal! (t "useCaf 1") 101 ((thunks-value "useCaf") 1))
  (check-equal! (t "useCaf 2") 102 ((thunks-value "useCaf") 2))
  (check-equal! (t "cafF: tick ran once") 1 ticks)
  (check-equal! (t "cafF: evaluated") 'evaluated (thunk-state (thunks-value "cafF")))
  (check-equal! (t "early, a CAF before mk1") 8 (apply1 (whnf (thunks-value "early")) 3))
  (check-equal! (t "loopy: <<loop>>") 'NonTermination
                (payload-of (lambda () (whnf (thunks-value "loopy")))))
  (check-equal! (t "locLoop: <<loop>>") 'NonTermination
                (payload-of (lambda () ((thunks-value "locLoop") 1))))
  (check-equal! (t "nest") 16 ((thunks-value "nest") 5))
  (check-equal! (t "many (thunkv)") 45 ((thunks-value "many") 1 2 3 4 5 6 7 8 9))
  (check-equal! (t "many8 (thunk8)") 36 ((thunks-value "many8") 1 2 3 4 5 6 7 8))
  (check-equal! (t "rec2") 8 ((thunks-value "rec2") 5)))

;; The define of main:Thunks.occ in the forms.
(define (thunks-define occ)
  (let ([sym (string->symbol (string-append "main:Thunks." occ))])
    (find (lambda (f) (eq? (cadr f) sym)) (cdr (unwrap thunks-forms)))))

(check-equal! "thunks: cafF is a CAF"
              '(define main:Thunks.cafF (make-thunk1 main:Thunks.cafF%t0 0))
              (thunks-define "cafF"))
(check! "thunks: many is a thunkv"
        (contains? (format "~s" (thunks-define "many"))
                   "(make-thunkv main:Thunks.many%t0"))
(check! "thunks: rec2 patches its thunk"
        (contains? (format "~s" (thunks-define "rec2")) "(thunk-s1-set! t%4 go%1)"))

(let ([so3 (string-append work "/Thunks-3.so")]
      [so2 (string-append work "/Thunks-2.so")])
  (compile-forms! thunks-forms so3 3)
  (check-thunks! "thunks, level 3" so3)
  (compile-forms! thunks-forms so2 2)
  (check-thunks! "thunks, level 2" so2))

;;; data.vcore and datalib.vcore, compiled and loaded here

(define data-path "tests/codegen/data.vcore")
(define datalib-path "tests/codegen/datalib.vcore")

(define (data-value occ)
  (top-level-value (string->symbol (string-append "main:Data." occ))))

;; A thunk that gives v.
(define (thunk-of v) (make-thunk1 (lambda (t n) v) 0))

;; Field i of the record r, by the rtd in the variable sym.
(define (field-of sym i r) ((record-accessor (top-level-value sym) i) r))

;; A record of the rtd in the variable sym.
(define (record-of sym . args) (apply (record-constructor (top-level-value sym)) args))

;; Loads the .so files at lib-path and path and calls their tops.
;; name says which.
(define (check-data! name lib-path path)
  (define (t what) (string-append name ": " what))
  (define (f occ) (data-value occ))
  (load lib-path)
  (load path)
  (check-equal! (t "isSome") '(0 1) (map (f "isSome") (list 0 ((f "mkSome") 5))))
  (check-equal! (t "fromOpt") '(7 9) (map (lambda (o) ((f "fromOpt") 7 o))
                                          (list 0 ((f "mkSome") 9))))
  (check-equal! (t "color: an enum") '(10 20 30) (map (f "color") '(0 1 2)))
  (check-equal! (t "mix: M0 is 0") 0 ((f "mkM0") 0))
  (check-equal! (t "mix") '(0 5 2)
                (map (f "mix") (list ((f "mkM0") 0) ((f "mkM1") 5) ((f "mkM2") 1 2))))
  (check-equal! (t "mkM1: the strict field holds the value") 6
                (field-of 'main:Data.M1%rtd 0 ((f "mkM1") (thunk-of 6))))
  (check-equal! (t "mkZed: a con with a zero field is a tag") 0 ((f "mkZed") 0))
  (check-equal! (t "get0, get63: 64 fields") '(1 2)
                (let ([r ((f "mk64") 1 2)]) (list ((f "get0") r) ((f "get63") r))))
  (check-equal! (t "notB: imported Bool") '(1 0) (map (f "notB") '(0 1)))
  (check-equal! (t "cyc: xs = 1 : xs, then take 5") 5 ((f "cyc") 5))
  (let ([xs ((f "cycList") 0)])
    (check! (t "cycList: the cdr is the list") (eq? (cdr xs) xs))
    (check-equal! (t "cycList: the car") 1 (car xs)))
  (check-equal! (t "sumTake: lazy cars") 6
                ((f "sumTake") 3 (list (thunk-of 1) 2 (thunk-of 3) 4)))
  (check-equal! (t "dataToTag#: enum") 2 ((f "tagColor") 2))
  (check-equal! (t "dataToTag#: mixed") '(0 1 2)
                (map (f "tagMix") (list ((f "mkM0") 0) ((f "mkM1") 3) ((f "mkM2") 1 2))))
  (check-equal! (t "dataToTag#: zero field") 0 ((f "tagZed") ((f "mkZed") 0)))
  (check-equal! (t "dataToTag#: List") '(0 1) (map (f "tagList") (list '() (list 1))))
  (check-equal! (t "dataToTag#: Bool") 1 ((f "tagBool") 1))
  (check-equal! (t "dataToTag#: T64") 0 ((f "tagT64") ((f "mk64") 1 2)))
  (check-equal! (t "dataToTag#: DataLib's P") 0 ((f "tagP") ((f "mkP") 1 2)))
  (check-equal! (t "cross-module: DataLib's sumP takes Data's P") 7
                ((top-level-value 'main:DataLib.sumP) ((f "mkP") 3 4)))
  (check! (t "cross-module: the same rtd")
          (eq? (record-rtd ((f "mkP") 1 2)) (top-level-value 'main:DataLib.P%rtd)))
  ;; Write-back: the field holds the value after the force.
  (let* ([r (record-of 'main:Data.Some%rtd (thunk-of 42))]
         [v ((f "forceSome") r)]
         [field (field-of 'main:Data.Some%rtd 0 r)])
    (check-equal! (t "write-back: forceSome") 42 v)
    (check! (t "write-back: the field is the value")
            (and (not (thunk? field)) (eq? field v))))
  (let* ([p (record-of 'main:Data.P2%rtd (thunk-of 3) (thunk-of 4))]
         [v ((f "fstP2") p)])
    (check-equal! (t "write-back: fstP2") 3 v)
    (check-equal! (t "write-back: the forced field") 3 (field-of 'main:Data.P2%rtd 0 p))
    (check-equal! (t "write-back: not the unused one") 'unevaluated
                  (thunk-state (field-of 'main:Data.P2%rtd 1 p))))
  (let* ([p (record-of 'main:Data.P2%rtd (thunk-of 3) (thunk-of 4))]
         [r ((f "lazyFst") p)])
    (check-equal! (t "no write-back in a thunk: lazyFst") 3
                  (whnf (field-of 'main:Data.Some%rtd 0 r)))
    (let ([field (field-of 'main:Data.P2%rtd 0 p)])
      (check! (t "no write-back in a thunk: the field is still the thunk") (thunk? field))
      (check-equal! (t "no write-back in a thunk: evaluated") 'evaluated
                    (thunk-state field))))
  (let* ([xs (list (thunk-of 8))]
         [v ((f "headForce") xs)])
    (check-equal! (t "write-back: headForce") 8 v)
    (check-equal! (t "write-back: the car is the value") 8 (car xs)))
  ;; Static cons, built at load.
  (check! (t "static: the cdr of xs is xs") (eq? (cdr (f "xs")) (f "xs")))
  (check-equal! (t "static: the car of xs, patched") 1 (car (f "xs")))
  (check-equal! (t "static: takeXs 5") 5 ((f "takeXs") 5))
  (check-equal! (t "static: pf's fields, patched") '(1 2)
                (list (field-of 'main:Data.P2%rtd 0 (f "pf"))
                      (field-of 'main:Data.P2%rtd 1 (f "pf"))))
  (check-equal! (t "static: sm's strict field") 2 ((f "mix") (f "sm"))))

(let ([lib3 (string-append work "/DataLib-3.so")]
      [lib2 (string-append work "/DataLib-2.so")]
      [so3 (string-append work "/Data-3.so")]
      [so2 (string-append work "/Data-2.so")]
      [lib-forms (lowered-forms datalib-path)]
      [forms (lowered-forms data-path)])
  (compile-forms! lib-forms lib3 3)
  (compile-forms! forms so3 3)
  (check-data! "data, level 3" lib3 so3)
  (compile-forms! lib-forms lib2 2)
  (compile-forms! forms so2 2)
  (check-data! "data, level 2" lib2 so2))

;;; A long lazy list in constant memory (plan §2.9)

;; The live heap: the bytes after a full collection.
(define (live-bytes)
  (collect (collect-maximum-generation))
  (bytes-allocated))

;; How often Probe.tick looks at the live heap, in elements.
(define tick-every 25000)

;; Calls (main:Data.occ n). Each element of the list calls Probe.tick,
;; which it defines anew: it looks at the live heap every tick-every
;; elements. Gives two values: the result, and the growth (the largest
;; live heap seen, minus the one before the call).
(define (heap-run! occ n)
  (let ([count 0]
        [peak 0])
    (define-top-level-value 'main:Probe.tick
      (lambda (s i)
        (set! count (+ count 1))
        (when (= 0 (remainder count tick-every))
          (set! peak (max peak (live-bytes))))
        i))
    (let* ([base (live-bytes)]
           [r ((data-value occ) n)])
      (values r (- peak base)))))

;; The growth of (main:Data.occ n), after a check of its result.
(define (growth! occ n expected)
  (let-values ([(r g) (heap-run! occ n)])
    (check-equal! (string-append "memory: " occ " " (number->string n)) expected r)
    g))

;; 0 + 1 + … + (n - 1).
(define (total n) (quotient (* n (- n 1)) 2))

;; Ten times more elements, from small to big. sumFrom sums a list
;; that no variable holds (tail calls), viaThunk one that only slot 2
;; of a thunk holds while it runs (slot clearing): their growth must
;; not depend on n. The negative controls show the test can catch a
;; leak: keep holds the head, and viaThunk with no slot clear (the
;; thunk2-s2-set! forms taken out) keeps it in the slot. Their growth
;; is more than 5 times larger at big; the others grow by less than a
;; tenth of keep's growth.
(let* ([small 50000]
       [big 500000]
       [noclear-so (string-append work "/Data-noclear.so")]
       [run (lambda (occ expected)
              (let ([g-small (growth! occ small (expected small))]
                    [g-big (growth! occ big (expected big))])
                (cons g-small g-big)))]
       [delta (lambda (g) (- (cdr g) (car g)))])
  (load (string-append work "/Data-3.so"))
  (let* ([sum (run "sumFrom" total)]
         [via (run "viaThunk" (lambda (n) (+ n (total n))))]
         [keep (run "keep" (lambda (n) (* 2 (total n))))])
    (compile-forms! (drop-forms 'thunk2-s2-set! (lowered-forms data-path)) noclear-so 3)
    (load noclear-so)
    (let ([noclear (run "viaThunk" (lambda (n) (+ n (total n))))])
      (check! "memory: keep's growth is linear (the negative control)"
              (> (cdr keep) (* 5 (car keep))))
      (check! "memory: viaThunk with no slot clear grows too (the negative control)"
              (> (cdr noclear) (* 5 (max (car noclear) 1))))
      (check! "memory: sumFrom runs in constant memory"
              (< (delta sum) (quotient (delta keep) 10)))
      (check! "memory: viaThunk runs in constant memory"
              (< (delta via) (quotient (delta keep) 10))))))

;;; tuples.vcore, compiled and loaded here (S04.T04)

(define tuples-path "tests/codegen/tuples.vcore")
(define tuples-forms (lowered-forms tuples-path))

(define (tup-value occ)
  (top-level-value (string->symbol (string-append "main:Tup." occ))))

;; The values that (run) returns, as a list.
(define (values-of run) (call-with-values run list))

;; The bytes that (run) allocates, the ones the GC freed too.
(define (allocated run)
  (let ([before (+ (bytes-allocated) (bytes-deallocated))])
    (run)
    (- (+ (bytes-allocated) (bytes-deallocated)) before)))

;; Calls (run) n times.
(define (repeat! n run)
  (let loop ([i 0])
    (when (< i n)
      (run)
      (loop (+ i 1)))))

;; Loads the .so at path and calls its tops. name says which.
(define (check-tuples! name path)
  (define (t what) (string-append name ": " what))
  (define (f occ) (tup-value occ))
  (load path)
  (check-equal! (t "qr: a prim in a fun tail gives 2 values") '(3 2)
                (values-of (lambda () ((f "qr") 17 5))))
  (check-equal! (t "useQr: through a call") 302 ((f "useQr") 17 5))
  (check-equal! (t "inlQr: inline") 302 ((f "inlQr") 17 5))
  (check-equal! (t "ret: the zero part goes, one value") '(7)
                (values-of (lambda () ((f "ret") 7 0))))
  (check-equal! (t "useRet") 8 ((f "useRet") 7))
  (check-equal! (t "uret: all zero, one value 0") '(0)
                (values-of (lambda () ((f "uret") 1))))
  (check-equal! (t "useU") 9 ((f "useU") 9))
  (check-equal! (t "tailQr: a tail call passes the values on") '(3 2)
                (values-of (lambda () ((f "tailQr") 17 5))))
  (check-equal! (t "useTail") 1 ((f "useTail") 17 5))
  (check-equal! (t "appT: an apply that returns 2 values") 11
                ((f "appT") (lambda (x) (values x 10)) 1))
  (check-equal! (t "useApp: through a pap") 5 ((f "useApp") 17 5))
  (check-equal! (t "mk5: the tag and a pointer dummy, 2 values") '(1 0)
                (values-of (lambda () ((f "mk5") 0))))
  (check-equal! (t "rt5: the sum round trip") 42 ((f "rt5") (lambda (u) 42) 7))
  (check-equal! (t "rtB: the other alt") 7 ((f "rtB") (lambda (u) 42) (thunk-of 7)))
  (check-equal! (t "shared: failure branches") '(0 0 1)
                (map (lambda (b c) ((f "shared") b c)) '(0 1 1) '(1 0 1)))
  (check-equal! (t "tj: a thunk nullary join") '(6 6)
                (map (lambda (b) ((f "tj") b (thunk-of 5))) '(0 1)))
  (check-equal! (t "count: a joinrec loop, 1e6 rounds") 2000000 ((f "count") 1000000))
  (check-equal! (t "inEval: a join in an eval rhs") '(8 10)
                (map (lambda (b) ((f "inEval") b 3 4)) '(0 1)))
  (check-equal! (t "inLv: a join in a let-values rhs") '(12 182)
                (map (lambda (b) ((f "inLv") b 3)) '(0 1)))
  (let ([p ((f "mkP") (thunk-of 5) (thunk-of 6))])
    (check-equal! (t "wbJ") 5 ((f "wbJ") 1 p))
    (check-equal! (t "wbJ: the field forced in the join is written back") 5
                  (field-of 'main:Tup.P%rtd 0 p))
    (check! (t "wbJ: the other field is not") (thunk? (field-of 'main:Tup.P%rtd 1 p))))
  (check-equal! (t "clo") '(15 16) (map (lambda (b) ((f "clo") b 3 4)) '(0 1)))
  ;; A join with free vars makes no closure. The control: esc's fun
  ;; escapes, so each call makes one. The bound is loose: less than a
  ;; byte a call, and a tenth of the control.
  (let* ([n 100000]
         [clo (f "clo")]
         [esc (f "esc")]
         [clo-bytes (allocated (lambda () (repeat! n (lambda () (clo 1 3 4)))))]
         [esc-bytes (allocated (lambda () (repeat! n (lambda () (esc 3 4)))))])
    (check! (t "closures: the control allocates") (> esc-bytes (* 10 n)))
    (check! (t "closures: a join makes none")
            (and (< clo-bytes n) (< clo-bytes (quotient esc-bytes 10))))))

;; The define of main:Tup.occ in the forms.
(define (tuples-define occ)
  (let ([sym (string->symbol (string-append "main:Tup." occ))])
    (find (lambda (f) (eq? (cadr f) sym)) (cdr (unwrap tuples-forms)))))

(check-equal! "tuples: qr returns the prim's values"
              '(define main:Tup.qr (lambda (x%0 y%1) (prim:quotRemInt^ x%0 y%1)))
              (tuples-define "qr"))
(check-equal! "tuples: ret drops its zero part"
              '(define main:Tup.ret (lambda (n%0 s%1) n%0))
              (tuples-define "ret"))
(check-equal! "tuples: mk5 returns the tag and the dummy"
              '(define main:Tup.mk5 (lambda (x%0) (let ([dummy%1 0]) (values 1 dummy%1))))
              (tuples-define "mk5"))
(check! "tuples: useQr binds 2 values"
        (contains? (format "~s" (tuples-define "useQr"))
                   "(let-values (((p%3 q%4) (main:Tup.qr x%0 y%1)))"))
(check! "tuples: shared's failure join drops its zero param"
        (contains? (format "~s" (tuples-define "shared"))
                   "(let ((fail%2 (lambda () 0)))"))
(check! "tuples: count's loop is a letrec"
        (contains? (format "~s" (tuples-define "count"))
                   "(letrec ((go%1 (lambda (i%2 acc%3)"))

(let ([so3 (string-append work "/Tup-3.so")]
      [so2 (string-append work "/Tup-2.so")])
  (compile-forms! tuples-forms so3 3)
  (check-tuples! "tuples, level 3" so3)
  (compile-forms! tuples-forms so2 2)
  (check-tuples! "tuples, level 2" so2))

;;; cont.vcore: the continuation primops (D301)

(define cont-forms (lowered-forms "tests/codegen/cont.vcore"))

;; The subforms of x that ok? accepts, x too.
(define (subforms ok? x)
  (append (if (ok? x) (list x) '())
          (if (pair? x)
              (let loop ([y x])
                (cond
                  [(pair? y) (append (subforms ok? (car y)) (loop (cdr y)))]
                  [else '()]))
              '())))

;; A predicate: is x a call (head …)?
(define (call-to head) (lambda (x) (and (pair? x) (eq? (car x) head))))

(define (cont-define occ)
  (let ([sym (string->symbol (string-append "main:Cont." occ))])
    (find (lambda (f) (and (pair? f) (eq? (car f) 'define) (eq? (cadr f) sym)))
          (cdr (unwrap cont-forms)))))

(check-equal! "cont: distinct makes two tags" '((prim:newPromptTag^) (prim:newPromptTag^))
              (subforms (call-to 'prim:newPromptTag^) (cont-define "distinct")))
(check-equal! "cont: no stub" '()
              (subforms (lambda (x) (and (pair? x) (eq? (car x) 'error) (pair? (cdr x))
                                         (equal? (cadr x) ''vhc)))
                        cont-forms))
(let ([calls (append (subforms (call-to 'prim:prompt^) cont-forms)
                     (subforms (call-to 'prim:control0^) cont-forms))])
  (check-equal! "cont: 7 prompt# and control0# calls" 7 (length calls))
  (check-equal! "cont: each takes a tag and a fun, no State#" '()
                (filter (lambda (c) (not (= (length c) 3))) calls)))

;; Loads the .so at path and calls the tops. name says which.
(define (check-cont! name path)
  (define (t what) (string-append name ": " what))
  (define (f occ) (top-level-value (string->symbol (string-append "main:Cont." occ))))
  (load path)
  (check-equal! (t "distinct: two tags from one token stay two") '(7)
                (values-of (lambda () ((f "distinct") 0))))
  (check-equal! (t "atInt: control0# at Int#, resumed") '(42)
                (values-of (lambda () ((f "atInt") 0))))
  (check-equal! (t "twice: k resumed twice") '(5)
                (values-of (lambda () ((f "twice") 0)))))

(let ([so3 (string-append work "/Cont-3.so")]
      [so2 (string-append work "/Cont-2.so")])
  (compile-forms! cont-forms so3 3)
  (check-cont! "cont, level 3" so3)
  (compile-forms! cont-forms so2 2)
  (check-cont! "cont, level 2" so2))

;;; foreign.vcore (and tests/lower/foreign.vcore), compiled and loaded
;;; here (S04.T05)

(define ccall-path "tests/codegen/foreign.vcore")
(define lower-foreign-path "tests/lower/foreign.vcore")
(define ccall-forms (lowered-forms ccall-path))

(define (ccall-value occ)
  (top-level-value (string->symbol (string-append "main:Ccall." occ))))

;; What Chez prints for the condition that (run) raises, or "no error".
(define (error-display run)
  (guard (c [#t (call-with-string-output-port (lambda (p) (display-condition c p)))])
    (run)
    "no error"))

(check! "closureSize# is not in the runtime (else pmiss is no stub: pick another)"
        (not (memq 'prim:closureSize^ runtime-names)))
(check! "stg_vhcProbe is not in the runtime" (not (memq 'rts:stg_vhcProbe runtime-names)))

;; A zeroed struct timeval for dynSel: select returns at once. A top
;; variable, so it stays alive across the call.
(define select-tv (make-pinned-bytevector 16 0))

;; Loads the .so at path and calls its tops. name says which.
(define (check-ccall! name path)
  (define (t what) (string-append name ": " what))
  (load path)
  (check-equal! (t "clen: strlen of a str") 5 ((ccall-value "clen") 0))
  (check-equal! (t "cabs1: labs") 7 ((ccall-value "cabs1") -7 0))
  (check-equal! (t "cabs2: labs, safe") 7 ((ccall-value "cabs2") -7 0))
  (check-equal! (t "cvoid: srand gives one value") 1
                (length (values-of (lambda () ((ccall-value "cvoid") 1 0)))))
  (check-equal! (t "cmiss: loads, raises at the call")
                "Exception in foreign-call: unresolved foreign symbol vhc_no_such_symbol"
                (error-display (lambda () ((ccall-value "cmiss") 1 0))))
  (check-equal! (t "csin: the eta fun") (sin 0.5) (((ccall-value "csin") 0.5) 0))
  (check-equal! (t "dynLabs: labs through its address") 7 ((ccall-value "dynLabs") -7 0))
  (check-equal! (t "dynLabsS: the same, safe") 8 ((ccall-value "dynLabsS") -8 0))
  (check-equal! (t "dynLlabs: llabs, through %d0 too") 9 ((ccall-value "dynLlabs") -9 0))
  (check-equal! (t "dynLabsI: interruptible") 6 ((ccall-value "dynLabsI") -6 0))
  (check-equal! (t "dynSel: select, 5 args") 0
                ((ccall-value "dynSel") (pinned-bytevector-address select-tv) 0))
  (check-equal! (t "cpanic: a panic, not a Haskell exception") "boom"
                (panic-of (lambda () ((ccall-value "cpanic") 0))))
  (check-equal! (t "cprobe: the stub")
                "Exception in vhc: unsupported primcall stg_vhcProbe"
                (error-display (lambda () ((ccall-value "cprobe") 1))))
  (check-equal! (t "cprobe: no Haskell exception") #f
                (guard (c [#t (haskell-exception? c)]) ((ccall-value "cprobe") 1)))
  (check-equal! (t "pmiss: the stub")
                "Exception in vhc: unsupported primop closureSize#"
                (error-display (lambda () ((ccall-value "pmiss") 1))))
  (check-equal! (t "order: the second write wins") 98
                ((ccall-value "order") (make-bytevector 1 0) 0))
  (check-equal! (t "both: no write dropped") (+ (* 97 256) 98)
                ((ccall-value "both") (make-bytevector 2 0) 0)))

;; Loads tests/lower/foreign.vcore's .so at path and calls its tops.
(define (check-lower-foreign! name path)
  (define (t what) (string-append name ": " what))
  (define (f occ) (top-level-value (string->symbol (string-append "main:Foreign." occ))))
  (load path)
  (check-equal! (t "fsin") (sin 0.25) (((f "fsin") 0.25) 0))
  (check-equal! (t "fcos") (cos 0.25) ((f "fcos") 0.25 0))
  (let ([cos-address ((foreign-label "cos" 'function))])
    (check-equal! (t "fdyn: the eta fun, safe") (cos 0.75)
                  (((f "fdyn") cos-address 0.75) 0))
    (check-equal! (t "fdynu: unsafe") (cos 1.5) ((f "fdynu") cos-address 1.5 0)))
  (check-equal! (t "fpan: a panic") "oops"
                (panic-of (lambda ()
                              ((f "fpan")
                               (string-literal-address
                                (make-string-literal (string->utf8 "oops")))
                               0))))
  (check-equal! (t "fprc: the stub") "Exception in vhc: unsupported primcall stg_vhcProbe"
                (error-display (lambda () ((f "fprc") 1)))))

(define (ccall-define occ)
  (let ([sym (string->symbol (string-append "main:Ccall." occ))])
    (find (lambda (f) (eq? (cadr f) sym)) (cdr (unwrap ccall-forms)))))

(check-equal! "foreign: one define per signature and safety, labs twice"
              '((define main:Ccall.%f0 (foreign-call "strlen" '(addr) 'word64 'unsafe))
                (define main:Ccall.%f1 (foreign-call "labs" '(int) 'int 'unsafe))
                (define main:Ccall.%f2 (foreign-call "labs" '(int) 'int 'safe))
                (define main:Ccall.%f3 (foreign-call "srand" '(word32) 'void 'unsafe))
                (define main:Ccall.%f4
                  (foreign-call "vhc_no_such_symbol" '(int) 'int 'unsafe))
                (define main:Ccall.%f5 (foreign-call "sin" '(double) 'double 'unsafe)))
              (map ccall-define '("%f0" "%f1" "%f2" "%f3" "%f4" "%f5")))
(check-equal! "foreign: one %d define per reps and safety, first-use order"
              '((define main:Ccall.%d0 (foreign-call-dynamic '(int) 'int 'unsafe))
                (define main:Ccall.%d1 (foreign-call-dynamic '(int) 'int 'safe))
                (define main:Ccall.%d2 (foreign-call-dynamic '(int) 'int 'interruptible))
                (define main:Ccall.%d3
                  (foreign-call-dynamic '(word32 addr addr addr addr) 'word32 'unsafe)))
              (map ccall-define '("%d0" "%d1" "%d2" "%d3")))
(check-equal! "foreign: dynLlabs shares %d0, so no %d4" #f (ccall-define "%d4"))
(check-equal! "foreign: the %f defines, then the %d ones, then the %l ones"
              '(main:Ccall.%f0 main:Ccall.%f1 main:Ccall.%f2 main:Ccall.%f3
                main:Ccall.%f4 main:Ccall.%f5 main:Ccall.%d0 main:Ccall.%d1
                main:Ccall.%d2 main:Ccall.%d3 main:Ccall.%l0 main:Ccall.%l1
                main:Ccall.%l2)
              (filter (lambda (sym)
                        (let ([str (symbol->string sym)])
                          (and (> (string-length str) 12)
                               (char=? (string-ref str 11) #\%)
                               (memv (string-ref str 12) '(#\f #\d #\l)))))
                      (map cadr
                           (filter (lambda (f) (and (pair? f) (eq? (car f) 'define)))
                                   (cdr (unwrap ccall-forms))))))
(check-equal! "foreign: a dynamic site, the address first"
              '(define main:Ccall.dynLabs
                 (lambda (x%0 s%1) (main:Ccall.%d0 (main:Ccall.%l0) x%0)))
              (ccall-define "dynLabs"))
(check-equal! "foreign: cabs2 (safe) has its own %f2"
              '(define main:Ccall.cabs2 (lambda (x%0 s%1) (main:Ccall.%f2 x%0)))
              (ccall-define "cabs2"))
(check-equal! "foreign: order's writes are nested lets"
              '(define main:Ccall.order
                 (lambda (mba%0 s%1)
                   (let ([s%2 (prim:writeCharArray^ mba%0 0 97)])
                     (let ([s%3 (prim:writeCharArray^ mba%0 0 98)])
                       (prim:readCharArray^ mba%0 0)))))
              (ccall-define "order"))

(let ([so3 (string-append work "/Ccall-3.so")]
      [so2 (string-append work "/Ccall-2.so")]
      [lower-forms (lowered-forms lower-foreign-path)]
      [lower3 (string-append work "/Foreign-3.so")]
      [lower2 (string-append work "/Foreign-2.so")])
  (compile-forms! ccall-forms so3 3)
  (check-ccall! "foreign, level 3" so3)
  (compile-forms! ccall-forms so2 2)
  (check-ccall! "foreign, level 2" so2)
  (compile-forms! lower-forms lower3 3)
  (check-lower-foreign! "lower foreign, level 3" lower3)
  (compile-forms! lower-forms lower2 2)
  (check-lower-foreign! "lower foreign, level 2" lower2))

;;; labels.vcore: label literals (S05.T01c)

(define labels-path "tests/codegen/labels.vcore")
(define labels-forms (lowered-forms labels-path))

(define (labels-value occ)
  (top-level-value (string->symbol (string-append "main:Labels." occ))))

(define (labels-define occ)
  (let ([sym (string->symbol (string-append "main:Labels." occ))])
    (find (lambda (f) (eq? (cadr f) sym)) (cdr (unwrap labels-forms)))))

(check-equal! "labels: one define per label, first-use order, RtsFlags once"
              '((define main:Labels.%l0 (foreign-label "RtsFlags" 'data))
                (define main:Labels.%l1 (foreign-label "enabled_capabilities" 'data))
                (define main:Labels.%l2 (foreign-label "free" 'function))
                (define main:Labels.%l3 (foreign-label "vhc_no_such_label" 'function))
                (define main:Labels.%l4 (foreign-label "backtraceFree" 'function))
                (define main:Labels.%l5 (foreign-label "vhc_label_probe" 'function)))
              (map labels-define '("%l0" "%l1" "%l2" "%l3" "%l4" "%l5")))
(check-equal! "labels: a use is a call"
              '(define main:Labels.pfree (lambda (i%0) (main:Labels.%l2)))
              (labels-define "pfree"))
(check-equal! "labels: flags shares %l0"
              '(define main:Labels.flags%t0
                 (lambda (%t %n) (let ([r%0 (main:Labels.%l0)]) r%0)))
              (labels-define "flags%t0"))

;; What Chez prints for a label of sym that is not found.
(define (unresolved-label sym)
  (string-append "Exception in foreign-label: unresolved foreign symbol " sym))

;; What Chez prints for the condition that (run) raises, and whether it
;; is a Haskell exception. Runs it once. Then the update-list head goes
;; back, as in payload-of. A CAF that raised stays a black hole: a
;; second force is <<loop>>, as for any Chez error in a thunk.
(define (label-error run)
  (let* ([saved (update-list-head)]
         [r (guard (c [#t (list (call-with-string-output-port
                                 (lambda (p) (display-condition c p)))
                                (haskell-exception? c))])
              (run)
              '("no error" #f))])
    (set-update-list-head! saved)
    r))

;; Loads the .so at path and calls its tops. name says which.
(define (check-labels! name path)
  (define (t what) (string-append name ": " what))
  (define (f occ) (labels-value occ))
  (load path)
  (check-equal! (t "user: TraceFlags.user is 0") 0 ((f "user") 11))
  (check-equal! (t "caps: enabled_capabilities is 1") 1 ((f "caps") 0))
  (let ([a ((f "pfree") 0)])
    (check-equal! (t "pfree: libc's free") (foreign-entry "free") a))
  (check-equal! (t "flags: the RtsFlags entry") (pinned-bytevector-address rts:RtsFlags)
                (whnf (f "flags")))
  (check-equal! (t "pmissing: loads, raises when forced")
                (list (unresolved-label "vhc_no_such_label") #f)
                (label-error (lambda () (whnf (f "pmissing")))))
  (check-equal! (t "pbt: no C address")
                '("Exception in foreign-label: rts:backtraceFree has no C address" #f)
                (label-error (lambda () (whnf (f "pbt"))))))

(let ([so3 (string-append work "/Labels-3.so")]
      [so2 (string-append work "/Labels-2.so")])
  (compile-forms! labels-forms so3 3)
  (check-labels! "labels, level 3" so3)
  (compile-forms! labels-forms so2 2)
  (check-labels! "labels, level 2" so2))

;;; xcall.vcore and xcalllib.vcore: calls of imported funs (S04.T06c)

(define xlib-path "tests/codegen/xcalllib.vcore")
(define xcall-path "tests/codegen/xcall.vcore")

;; XCall is lowered against XLib's real iface (the IR one), and stubs
;; for the rest.
(define xlib-v (read-vcore xlib-path))
(define xcall-v (read-vcore xcall-path))
(define xlib-ir (lower-with-stubs xlib-v))
(define xcall-imports (stub-imports-with xcall-v (list (ir->iface xlib-ir 0 0))))
(define xcall-ir (lower-vcore xcall-v xcall-imports))
(check-equal! "xcall: IR lint" '()
              (map lint-problem->string
                   (lint-ir (vcore->lint-env xcall-v xcall-imports) xcall-ir)))
(define xlib-forms (module->forms xlib-ir (stub-imports xlib-v) runtime-names))
(define xcall-forms (module->forms xcall-ir xcall-imports runtime-names))

;; The define of main:XCall.occ in the forms.
(define (xcall-define occ)
  (let ([sym (string->symbol (string-append "main:XCall." occ))])
    (find (lambda (f) (eq? (cadr f) sym)) (cdr (unwrap xcall-forms)))))

(check-equal! "xcall: a direct call of an imported fun"
              '(define main:XCall.useAdd (lambda (x%0) (main:XLib.add2 x%0 10)))
              (xcall-define "useAdd"))
(check-equal! "xcall: the State# arg is passed as 0"
              '(define main:XCall.useSt (lambda (n%0) (main:XLib.st 0 n%0)))
              (xcall-define "useSt"))
(check-equal! "xcall: a pap of an imported fun is a lambda of the rest"
              '(define main:XCall.papPair
                 (lambda (a%0 b%1)
                   (let ([p%2 (lambda (%v1) (main:XLib.pairSum a%0 b%1 %v1))]) p%2)))
              (xcall-define "papPair"))
(check-equal! "xcall: a let of an imported pap is a lambda, no thunk (S06.T01d)"
              '(define main:XCall.letPapI
                 (lambda (x%0)
                   (let ([h%1 (lambda (%v1) (main:XLib.add2 x%0 %v1))]) (apply1 h%1 3))))
              (xcall-define "letPapI"))
(check-equal! "xcall: a call of an own alias top calls its target (S06.T01e)"
              '(define main:XCall.useIncA (lambda (x%0) (main:XLib.add2 x%0 1)))
              (xcall-define "useIncA"))

(define (xcall-value occ)
  (top-level-value (string->symbol (string-append "main:XCall." occ))))

;; Loads the .so of XLib then XCall and calls the tops.
(define (check-xcall! name lib-path path)
  (define (t what) (string-append name ": " what))
  (define (f occ) (xcall-value occ))
  (load lib-path)
  (load path)
  (check-equal! (t "useAdd") 11 ((f "useAdd") 1))
  (check-equal! (t "papAdd") 7 (apply1 ((f "papAdd") 3) 4))
  (check-equal! (t "useAdder: a call then an apply") 12 ((f "useAdder") 3 4))
  (check-equal! (t "useSt") 6 ((f "useSt") 5))
  (check-equal! (t "usePair: a tuple arg, flattened") 6 ((f "usePair") 1 2))
  (check-equal! (t "papPair") 9 (apply1 ((f "papPair") 1 2) 3))
  (check-equal! (t "useUnit") 7 ((f "useUnit") 0))
  (check-equal! (t "useIO: an IO result") 5 ((f "useIO") 4))
  (check-equal! (t "useOne: a static con") 3 ((f "useOne") 2))
  (check-equal! (t "mkS: a strict field") 1 ((f "getS") ((f "mkS") 0)))
  (check-equal! (t "cafV: not forced at load") 'unevaluated
                (thunk-state (top-level-value 'main:XLib.cafV)))
  (check-equal! (t "useCaf") 43 ((f "useCaf") 1))
  (check-equal! (t "cafV: forced by useCaf") 'evaluated
                (thunk-state (top-level-value 'main:XLib.cafV)))
  (check-equal! (t "useNospec") 3 ((f "useNospec") 2))
  (check-equal! (t "papTop: a caf of a pap") 6 (apply1 (whnf (f "papTop")) 1))
  ;; Imported paps as values (S06.T01d), and the cases that stay thunks.
  (check-equal! (t "letPapI") 7 ((f "letPapI") 4))
  (check-equal! (t "letPapCon") 4 ((f "letPapCon") 1 2))
  (check-equal! (t "argPap") 15 ((f "argPap") 5))
  (check-equal! (t "satLet") 6 ((f "satLet") 3))
  (check-equal! (t "pairLet") 6 ((f "pairLet") 1 2))
  (check-equal! (t "cafLet") 43 ((f "cafLet") 1))
  (check-equal! (t "recPap: a pap in a rec group") 6 ((f "recPap") 3))
  (check-equal! (t "pSpec") 5 ((f "pSpec") 1))
  (check-equal! (t "pNoSpec: quotInt# by 0 never runs") 5 ((f "pNoSpec") 7))
  (check-equal! (t "pRecUnl") 5 ((f "pRecUnl") 1))
  (check-equal! (t "pAlias") 4 ((f "pAlias") 1))
  (check-equal! (t "pRecArg: a pap of a group thunk") 6 ((f "pRecArg") 2))
  (check-equal! (t "sfPap: a pap in a strict field") 4 ((f "sfPap") 1))
  (check-equal! (t "polyPap") 9 ((f "polyPap") 9))
  ;; Own alias tops (S06.T01e): the calls go to the target, so the
  ;; alias's own thunk is never forced.
  (check-equal! (t "useIncA") 5 ((f "useIncA") 4))
  (check-equal! (t "letIncA") 6 ((f "letIncA") 4))
  (check-equal! (t "useCafA") 43 ((f "useCafA") 1))
  (check-equal! (t "incA, cafA: not forced") '(unevaluated unevaluated)
                (list (thunk-state (f "incA")) (thunk-state (f "cafA")))))

(let ([lib3 (string-append work "/XLib-3.so")]
      [so3 (string-append work "/XCall-3.so")]
      [lib2 (string-append work "/XLib-2.so")]
      [so2 (string-append work "/XCall-2.so")])
  (compile-forms! xlib-forms lib3 3)
  (compile-forms! xcall-forms so3 3)
  (check-xcall! "xcall, level 3" lib3 so3)
  (compile-forms! xlib-forms lib2 2)
  (compile-forms! xcall-forms so2 2)
  (check-xcall! "xcall, level 2" lib2 so2))

;;; Through bin/vhc-backend

;; Stub ifaces (tests iface-stubs) of what the fixtures import: compile
;; needs a .vbi for each import. --out is searched first, so Data
;; reads the DataLib.vbi that the same run writes, not its stub.
(define stubs
  (write-stub-ifaces! (string-append work "/stubs")
                      (map (lambda (path)
                             (let-values ([(v diags) (read-core-file path)])
                               (unless v (error 'stubs "does not read" path))
                               v))
                           (list funs-path data-path datalib-path tuples-path thunks-path
                                 ccall-path lower-foreign-path xlib-path xcall-path
                                 labels-path))))

;; Runs bin/vhc-backend compile with args, the stubs searched after
;; --out.
(define (vhc-backend args)
  (run-capture (string-append "timeout 120 " (scheme-bin) " --script bin/vhc-backend "
                              "compile --iface-dir " stubs " " args)))

(let ([out (string-append work "/cli")])
  (let-values ([(status o e)
                (vhc-backend (string-append "--out " out " --dump-scheme "
                                            funs-path))])
    (check-equal! "cli: status 0" 0 status)
    (check-equal! "cli: no stderr" "" e)
    (check-equal! "cli: --dump-scheme prints the forms" funs-forms (read-datums o))
    (check-equal! "cli: the files, no .tmp" '("Funs.so" "Funs.vbi")
                  (list-sort string<? (directory-list (string-append out "/main"))))
    (check-funs! "cli" (string-append out "/main/Funs.so"))
    (check! "cli: level 3 by default" (not (unbound-checked?)))))

(let ([out (string-append work "/cli2")])
  (let-values ([(status o e)
                (vhc-backend (string-append "--out " out " --level 2 "
                                            funs-path))])
    (check-equal! "cli --level 2: status 0" 0 status)
    (check-equal! "cli --level 2: no stdout" "" o)
    (check-funs! "cli --level 2" (string-append out "/main/Funs.so"))
    (check! "cli --level 2: an unbound variable raises" (unbound-checked?))))

(let ([out (string-append work "/cli-data")])
  (let-values ([(status o e)
                (vhc-backend (string-append "--out " out " " datalib-path " "
                                            data-path))])
    (check-equal! "cli data: status 0" 0 status)
    (check-equal! "cli data: no stderr" "" e)
    (check-data! "cli data" (string-append out "/main/DataLib.so")
                 (string-append out "/main/Data.so"))))

(let ([out (string-append work "/cli-tuples")])
  (let-values ([(status o e)
                (vhc-backend (string-append "--out " out " " tuples-path))])
    (check-equal! "cli tuples: status 0" 0 status)
    (check-equal! "cli tuples: no stderr" "" e)
    (check-tuples! "cli tuples" (string-append out "/main/Tup.so"))))

(let ([out (string-append work "/cli-xcall")])
  (let-values ([(status o e)
                (vhc-backend (string-append "--out " out " " xlib-path " " xcall-path))])
    (check-equal! "cli xcall: status 0" 0 status)
    (check-equal! "cli xcall: no stderr" "" e)
    (check-xcall! "cli xcall" (string-append out "/main/XLib.so")
                  (string-append out "/main/XCall.so"))))

(let ([out (string-append work "/cli-thunks")])
  (let-values ([(status o e)
                (vhc-backend (string-append "--out " out " " thunks-path))])
    (check-equal! "cli thunks: status 0" 0 status)
    (check-equal! "cli thunks: no stderr" "" e)
    (check-thunks! "cli thunks" (string-append out "/main/Thunks.so"))))

(let ([out (string-append work "/cli-foreign")])
  (let-values ([(status o e)
                (vhc-backend (string-append "--out " out " --dump-scheme "
                                            ccall-path " " lower-foreign-path))])
    (check-equal! "cli foreign: status 0" 0 status)
    (check-equal! "cli foreign: no stderr" "" e)
    (check-equal! "cli foreign: --dump-scheme prints the forms"
                  (append ccall-forms (lowered-forms lower-foreign-path))
                  (read-datums o))
    (check-ccall! "cli foreign" (string-append out "/main/Ccall.so"))
    (check-lower-foreign! "cli lower foreign" (string-append out "/main/Foreign.so"))))

(let ([out (string-append work "/cli-labels")])
  (let-values ([(status o e)
                (vhc-backend (string-append "--out " out " --dump-scheme " labels-path))])
    (check-equal! "cli labels: status 0" 0 status)
    (check-equal! "cli labels: no stderr" "" e)
    (check-equal! "cli labels: --dump-scheme prints the forms" labels-forms
                  (read-datums o))
    (check-labels! "cli labels" (string-append out "/main/Labels.so"))))

;; Load order (D242 (4)): the module is loaded before the C library
;; that has the label's symbol, as vhc-link's trailer does. The label
;; is found at its first use, after the library. Needs cc.
(define (label-order-part!)
  (let ([so (string-append work "/Labels-order.so")]
        [src (string-append work "/probe.c")]
        [lib (string-append work "/libprobe.so")])
    (compile-forms! labels-forms so 3)
    (load so)
    ;; A fun, no thunk: a failed lookup is not kept, the next use looks
    ;; again.
    (check-equal! "label order: not there yet"
                  (list (unresolved-label "vhc_label_probe") #f)
                  (label-error (lambda () ((labels-value "pext") 0))))
    (check-equal! "label order: still not there"
                  (list (unresolved-label "vhc_label_probe") #f)
                  (label-error (lambda () ((labels-value "pext") 0))))
    (with-output-to-file src
      (lambda () (display "int vhc_label_probe(void) { return 7; }\n"))
      'replace)
    (check-equal! "label order: cc" 0
                  (system (string-append "cc -shared -fPIC -o " lib " " src)))
    (load-shared-object lib)
    (let ([a ((labels-value "pext") 0)])
      (check-equal! "label order: found after the library"
                    (foreign-entry "vhc_label_probe") a))))

(if (zero? (system "command -v cc >/dev/null 2>&1"))
    (label-order-part!)
    (printf "codegen: no cc on PATH, label load-order test skipped\n"))

;;; static.vcore: static forms (Note [Static forms] in (vhc backend
;;; statics)). read-vcore floats them, as compile does.

(define static-path "tests/codegen/static.vcore")
(define static-v (read-vcore static-path))
(define static-ir (lower-with-stubs static-v))
(define static-imports (stub-imports static-v))

(check-equal! "static: IR lint" '()
              (map lint-problem->string
                   (lint-ir (lint-env-with-stubs static-v) static-ir)))

;; runtime-names with and without spt-insert!: the runtime has it;
;; names-no-spt checks the other case.
(define names-no-spt (filter (lambda (s) (not (eq? s 'spt-insert!))) runtime-names))
(define names-spt (cons 'spt-insert! names-no-spt))

;; The insert of form k of main:Static.
(define (spt-form k)
  (let-values ([(k1 k2) (static-key "main" "Static" k)])
    (list 'spt-insert! k1 k2 (string->symbol (string-append "main:Static.$static:"
                                                            (number->string k))))))

(let* ([forms (unwrap (module->forms static-ir static-imports names-spt))]
       [n (length forms)])
  (check-equal! "static: the inserts come last, in K order"
                (list (spt-form 0) (spt-form 1))
                (list-tail forms (- n 2)))
  (check! "static: before them, the defines and patches"
          (not (eq? (car (list-ref forms (- n 3))) 'spt-insert!)))
  (check! "static: the keys are the static-key of main:Static:K"
          (equal? (cdr (spt-form 0))
                  (list 6435540108448322637 7662443238932532518
                        (string->symbol "main:Static.$static:0")))))

(check-equal! "static: no spt-insert! in the runtime, no insert" '()
              (filter (lambda (f) (and (pair? f) (eq? (car f) 'spt-insert!)))
                      (unwrap (module->forms static-ir static-imports names-no-spt))))

;; The calls of the recorder that stands in for spt-insert!, last
;; first.
(define spt-calls '())

;; forms with the runtime's spt-insert! hidden, if it has one, so the
;; recorder is called.
(define (hide-runtime-spt forms)
  (if (memq 'spt-insert! runtime-names)
      (cons '(import (except (vhc runtime) spt-insert!)) (cdr forms))
      forms))

;; Loads the forms made with spt-insert! (the recorder stands in for
;; the runtime's) and checks the table and the values. unpackCString#
;; gets a stub: nothing forces the info here.
(let ([so (string-append work "/Static.so")]
      [unpack (string->symbol "ghc-internal:GHC.Internal.CString.unpackCString#")])
  (define-top-level-value 'spt-insert!
    (lambda (k1 k2 v) (set! spt-calls (cons (list k1 k2 v) spt-calls))))
  (define-top-level-value unpack (lambda (a) '()))
  (compile-forms! (hide-runtime-spt (module->forms static-ir static-imports names-spt))
                  so 2)
  (load so)
  (let* ([top (lambda (occ) (top-level-value (string->symbol
                                               (string-append "main:Static." occ))))]
         [calls (reverse spt-calls)]
         [field (lambda (r i) ((record-accessor (record-rtd r) i) r))])
    (check-equal! "static load: two inserts" 2 (length calls))
    (check! "static load: each inserts its $static top, not yet forced"
            (and (eq? (caddr (car calls)) (top "$static:0"))
                 (eq? (caddr (cadr calls)) (top "$static:1"))
                 (eq? (thunk-state (top "$static:0")) 'unevaluated)))
    (check-equal! "static load: the keys"
                  (map (lambda (k) (list-head (cdr (spt-form k)) 2)) '(0 1))
                  (map (lambda (c) (list (car c) (cadr c))) calls))
    (let ([p (whnf (top "$static:0"))])
      (check-equal! "static load: $static:0 is StaticPtr K1 K2 _ val"
                    (list 6435540108448322637 7662443238932532518 (whnf (top "val")))
                    (list (field p 0) (field p 1) (whnf (field p 3)))))
    (check! "static load: $static:1 holds a function"
            (procedure? (whnf (field (whnf (top "$static:1")) 3))))
    (check-equal! "static load: deRef takes val out of ptr" (whnf (top "val"))
                  (whnf (top "deRef")))))

;; --dump-scheme of the same module through bin/vhc-backend: the forms
;; of the floated module, as in process.
(let ([out (string-append work "/cli-static")]
      [stubs (write-stub-ifaces! (string-append work "/static-stubs") (list static-v))])
  (let-values ([(status o e)
                (run-capture (string-append "timeout 120 " (scheme-bin)
                                            " --script bin/vhc-backend compile"
                                            " --iface-dir " stubs " --out " out
                                            " --dump-scheme " static-path))])
    (check-equal! "cli static: status 0" 0 status)
    (check-equal! "cli static: no stderr" "" e)
    (check-equal! "cli static: --dump-scheme prints the forms"
                  (module->forms static-ir static-imports runtime-names)
                  (read-datums o))))

;;; Foreign exports: step 8 of Note [Module forms]. Only when the
;;; runtime exports register-foreign-export!.

(define names-no-reg
  (filter (lambda (s) (not (eq? s 'register-foreign-export!))) runtime-names))
(define names-reg (cons 'register-foreign-export! names-no-reg))

(define fexports-v (read-vcore "tests/lower/fexports.vcore"))
(define fexports-ir (lower-with-stubs fexports-v))
(define fexports-imports (stub-imports fexports-v))

;; The register form of export k of main:Fexports, its C name and
;; signature string.
(define (reg-form k cname sig)
  (list 'register-foreign-export!
        (string-append "vhc_export_main_Fexports_" (number->string k)) cname sig
        (string->symbol (string-append "main:Fexports.f" (number->string k)))))

(let* ([forms (unwrap (module->forms fexports-ir fexports-imports names-reg))]
       [n (length forms)])
  (check-equal! "fexports: the registers come last, in K order"
                (list (reg-form 0 "fx_i32" "io int32 > int32")
                      (reg-form 1 "fx_dbl" "pure double > double")
                      (reg-form 2 "fx_bool" "io bool > bool")
                      (reg-form 3 "fx_char" "io word32 > word32")
                      (reg-form 4 "fx_unit" "io > void")
                      (reg-form 5 "fx_ptrs" "io addr addr > int32")
                      (reg-form 6 "fx_mixed" "io addr addr word8 float int > int")
                      (reg-form 7 "fx_pure_unit" "pure int > void")
                      (reg-form 8 "fx_ints"
                                (string-append "io int8 int16 int64 word word16 word32"
                                               " word64 > word64"))
                      (reg-form 9 "fx_const" "pure > int"))
                (list-tail forms (- n 10)))
  (check! "fexports: before them, the defines"
          (eq? (car (list-ref forms (- n 11))) 'define)))

(check-equal! "fexports: no register-foreign-export! in the runtime, no register" '()
              (filter (lambda (f) (and (pair? f) (eq? (car f) 'register-foreign-export!)))
                      (unwrap (module->forms fexports-ir fexports-imports names-no-reg))))

;; Static.vcore with an export of val: the register comes after the
;; spt-insert!s.
(let* ([val (find (lambda (t) (string=? (core:e-occ (ir:var-name (ir:top-bndr t))) "val"))
                  (ir:module-binds static-ir))]
       [m (ir:module-with-fexports
           static-ir
           (list (ir:make-fexport_entry "val_c" '() (ir:make-c_rep core:int) #f
                                        (ir:top-bndr val))))]
       [forms (unwrap (module->forms m static-imports (cons 'register-foreign-export!
                                                            names-spt)))]
       [n (length forms)])
  (check-equal! "fexports: after the spt-insert!s"
                (list (spt-form 0) (spt-form 1)
                      (list 'register-foreign-export! "vhc_export_main_Static_0" "val_c"
                            "pure > int" (string->symbol "main:Static.val")))
                (list-tail forms (- n 3))))
