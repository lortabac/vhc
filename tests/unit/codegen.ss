;;; (vhc backend codegen) and the .so of vhc-backend compile (spec §9.1,
;;; S04.T01, T02): forms of hand-built IR compared as datums, slot
;;; clearing, then tests/codegen/funs.vcore and thunks.vcore compiled
;;; at levels 3 and 2, loaded in this process and called, then the
;;; same through bin/vhc-backend.
(import (chezscheme) (tests harness) (tests unit-util)
        (vhc core read)
        (only (vhc core text) diag->line)
        (vhc backend lower)
        (vhc backend ir-lint)
        (vhc backend codegen)
        (only (vhc backend names) decode-thunk-code decode-local top-symbol)
        (only (vhc runtime apply) apply1)
        (only (vhc runtime thunk) whnf thunk-state update-list-head
              set-update-list-head!)
        (only (vhc runtime exception) haskell-exception? haskell-exception-payload)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types ir) ir:))

(define work "build/test-codegen")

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
  (ir:make-module "main" "M" 1 '() '() tops strings))

;; The forms of a module with a top f, a fun with params and body,
;; then a top io that f may call.
(define (fun-forms params body)
  (module->forms (module-of (list (top "f" (fun params body)) io-top) '())))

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
              (module->forms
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
              (module->forms
               (module-of
                (list (top "f" (fun (list x)
                                    (ir:make-call (top-var "g") (list (use x) ir:void))))
                      (top "g" (fun (list x state) (atom (use x)))))
                '())))

(define imported (ir:make-var (core:make-e "u" "O" "g") core:lifted #t))

(check-equal! "a call of an imported fun: not yet"
              "not yet: call of an imported fun (S04.T06)"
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
              (module->forms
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

(let ([array (local-var "a" 7 core:unlifted #t)])
  (check-equal! "a primop: the zero args go"
                '(prim:readArray^ a%7 x%0)
                (body-code (list x array state)
                           (ir:make-prim (ir:make-primop "readArray#")
                                         (list (use array) (use x) (use state))
                                         ir:read_write_effect #f))))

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
  (module->forms (module-of (list (top "f" (fun params body))) '())))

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
                (module->forms
                 (module-of
                  (list (top "k" (thunk (ir:make-let b (thunk (apply-g (list (int 1))))
                                                     (apply-g (list (use b)))))))
                  '()))))

(check-equal! "CAF with a free var: an internal error"
              "a CAF with free vars"
              (error-text
               (lambda ()
                 (module->forms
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
       [forms (module->forms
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

;;; Not yet

(define (not-yet-of tops) (error-text (lambda () (module->forms (module-of tops '())))))

;; The text of the error of a module with one top f = fun [x] body.
(define (not-yet-body body) (not-yet-of (list (top "f" (fun (list x) body)))))

(check-equal! "not yet: con top" "not yet: con top (S04.T03)"
              (not-yet-of (list (top "c" (ir:make-con (top-name "C") '())))))
(check-equal! "not yet: a con in a letrec" "not yet: con (S04.T03)"
              (let ([c (fun-var "c" 2)])
                (not-yet-body
                 (ir:make-letrec (list (ir:make-bind c (ir:make-con (top-name "C") '())))
                                 (atom (use c))))))
(check-equal! "not yet: values" "not yet: values (S04.T04)"
              (not-yet-body (ir:make-values (list (use x)))))
(check-equal! "not yet: join" "not yet: join (S04.T04)"
              (not-yet-body (ir:make-join (core:make-l "j" 9) '() (atom (use x))
                                          (atom (use x)))))
(check-equal! "not yet: foreign call" "not yet: foreign call (S04.T05)"
              (not-yet-body (ir:make-prim (ir:make-foreign core:ccall core:unsafe
                                                           (core:make-static "f" #t)
                                                           (list core:int) core:int)
                                          (list (use x)) ir:read_write_effect #t)))
(check-equal! "not yet: case on a constructor" "not yet: case on a constructor (S04.T03)"
              (let ([a (ir:make-alt (core:make-acon (top-name "C")) '() (atom (int 1)))])
                (not-yet-body (ir:make-case (use x) (list a)))))

;;; funs.vcore, compiled and loaded here

(define funs-path "tests/codegen/funs.vcore")

(define funs-vcore
  (let-values ([(v diags) (read-core-file funs-path)])
    (check-equal! "funs: reads" '() (map diag->line diags))
    (unless v (error 'funs-vcore "does not read"))
    v))

(define funs-ir (lower-vcore funs-vcore))

(check-equal! "funs: IR lint" '()
              (map lint-problem->string (lint-ir (vcore->lint-env funs-vcore) funs-ir)))

(define funs-forms (module->forms funs-ir))

(check-equal! "funs: import first" '(import (vhc runtime)) (car funs-forms))

;; The define of main:Funs.occ in the forms.
(define (define-of occ)
  (let ([sym (string->symbol (string-append "main:Funs." occ))])
    (find (lambda (f) (and (eq? (car f) 'define) (eq? (cadr f) sym))) funs-forms)))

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
               '()))
   so 2)
  (load so)
  (check-equal! "level 2: dropped param passed on"
                '(42 42 0)
                (map (lambda (occ)
                       (let ([sym (string->symbol (string-append "main:M." occ))])
                         ((top-level-value sym) 1)))
                     '("toTop" "toApply" "tail"))))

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
      '()))))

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

;; The local symbols in form that no enclosing lambda, let, let* or
;; letrec binds. A missed free var would be one: unbound, which only
;; level 2 checks.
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

(define (lowered-ir path)
  (let-values ([(v diags) (read-core-file path)])
    (unless v (error 'lowered-ir "does not read" path))
    (let ([ir (lower-vcore v)])
      (check-equal! (string-append path ": IR lint") '()
                    (map lint-problem->string (lint-ir (vcore->lint-env v) ir)))
      ir)))

(for-each
 (lambda (path)
   (let* ([forms (module->forms (lowered-ir path))]
          [so (string-append work "/smoke-" (path-root (path-last path)) ".so")])
     (check-equal! (string-append path ": no unbound local") '()
                   (fold-right (lambda (f acc) (append (unbound-locals f) acc))
                               '()
                               forms))
     (compile-forms! forms so 2)
     (load so)
     (check! (string-append path ": loads at level 2") #t)))
 '("tests/lower/anf.vcore" "tests/lower/calls.vcore" "tests/lower/decls.vcore"
   "tests/lower/erasure.vcore" "tests/lower/magic.vcore" "tests/lower/tail.vcore"
   "tests/core/sexp/pass/decls.vcore" "tests/codegen/thunks.vcore"))

;;; thunks.vcore, compiled and loaded here

(define thunks-path "tests/codegen/thunks.vcore")
(define thunks-forms (module->forms (lowered-ir thunks-path)))

(define (thunks-value occ)
  (top-level-value (string->symbol (string-append "main:Thunks." occ))))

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
    (find (lambda (f) (eq? (cadr f) sym)) (cdr thunks-forms))))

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

;;; Through bin/vhc-backend

(define (vhc-backend args)
  (run-capture (string-append "timeout 120 " (scheme-bin) " --script bin/vhc-backend "
                              args)))

(let ([out (string-append work "/cli")])
  (let-values ([(status o e)
                (vhc-backend (string-append "compile --out " out " --dump-scheme "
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
                (vhc-backend (string-append "compile --out " out " --level 2 "
                                            funs-path))])
    (check-equal! "cli --level 2: status 0" 0 status)
    (check-equal! "cli --level 2: no stdout" "" o)
    (check-funs! "cli --level 2" (string-append out "/main/Funs.so"))
    (check! "cli --level 2: an unbound variable raises" (unbound-checked?))))

(let ([out (string-append work "/cli-thunks")])
  (let-values ([(status o e)
                (vhc-backend (string-append "compile --out " out " " thunks-path))])
    (check-equal! "cli thunks: status 0" 0 status)
    (check-equal! "cli thunks: no stderr" "" e)
    (check-thunks! "cli thunks" (string-append out "/main/Thunks.so"))))

;; Codegen can't do Cons's cons yet: an internal error, no .so.
(let ([out (string-append work "/cli-bad")]
      [path "tests/lower/cons.vcore"])
  (let-values ([(status o e) (vhc-backend (string-append "compile --out " out " " path))])
    (check-equal! "cli, not yet: status 2" 2 status)
    (check-equal! "cli, not yet: message"
                  (string-append "vhc-backend: " path ": internal error: Exception in"
                                 " local-rhs->datum: not yet: con (S04.T03)\n")
                  e)
    (check! "cli, not yet: no .so"
            (not (file-exists? (string-append out "/main/Cons.so"))))))
