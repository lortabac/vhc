;;; Tests for (vhc backend lower-env) and (vhc backend lower), in
;;; process: the env on tests/core/sexp/pass/exprs.vcore, and the
;;; lowering of the fixtures under tests/lower, compared as datums.
;;; Each fixture must read and lint clean first, and its IR passes the
;;; IR lint (vhc backend ir-lint) and prints back (vhc backend
;;; ir-print). What M2 never lowers raises "unsupported in M2: ".
(import (chezscheme) (tests harness) (tests unit-util) (tests iface-stubs)
        (only (ychr var) compound? term-functor term-args)
        (vhc match)
        (vhc core read)
        (vhc core lint)
        (only (vhc core text) diag->line)
        (vhc backend lower-env)
        (vhc backend lower)
        (vhc backend join-points)
        (only (vhc backend rep) peel)
        (vhc backend ir-lint)
        (only (vhc backend ir-print) print-ir-top print-ir-module)
        (only (vhc core print) print-fragment)
        (only (vhc backend core-iface) vcore->iface)
        (only (vhc backend ir-iface) ir->iface)
        (only (vhc backend iface) print-iface)
        (only (vhc backend statics) float-statics static-key)
        (prefix (ychr ground-types iface) iface:)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types core_file) cf:)
        (prefix (ychr ground-types ir) ir:)
        (prefix (ychr ground-types lower) lower:))

;;; Helpers

;; sym without its xxx__ prefix (core__, ir__, lower__).
(define (strip-prefix sym)
  (let* ([s (symbol->string sym)]
         [n (string-length s)])
    (let loop ([i 0])
      (cond
        [(>= (+ i 1) n) sym]
        [(and (char=? (string-ref s i) #\_) (char=? (string-ref s (+ i 1)) #\_))
         (string->symbol (substring s (+ i 2) n))]
        [else (loop (+ i 1))]))))

;; A term as a datum, prefixes dropped: (var (l "x" 0) lifted #f).
(define (ir->datum v)
  (cond
    [(compound? v)
     (cons (strip-prefix (term-functor v))
           (map ir->datum (vector->list (term-args v))))]
    [(pair? v) (map ir->datum v)]
    [(symbol? v) (strip-prefix v)]
    [else v]))

;; The vcore at path. It must read with no diag.
(define (read-ok path)
  (let-values ([(v diags) (read-core-file path)])
    (check-equal! (string-append path ": reads") '() (map diag->line diags))
    (unless v (error 'read-ok "does not read" path))
    v))

;; The same, and it must lint with no diag too.
(define (read-clean path)
  (let ([v (read-ok path)])
    (check-equal! (string-append path ": lints") '()
                  (map diag->line (lint-vcore path v)))
    v))

;; The message of the error lowering v raises, or "no error".
(define (lower-message v)
  (guard (c [(message-condition? c) (condition-message c)])
    (lower-with-stubs v)
    "no error"))

(define (e-name m occ) (core:make-e "main" m occ))
(define (ghc m occ) (core:make-e "ghc-internal" m occ))

(define int-ty (core:make-tcon (ghc "GHC.Internal.Types" "Int") '()))

;; A lifted id binder of type Int.
(define (int-id name) (core:make-id name int-ty core:lifted #f))

;;; The env, on exprs.vcore (a reader fixture: it does not lint, its
;;; externals are cut short)

(define exprs (read-ok "tests/core/sexp/pass/exprs.vcore"))
(define env (lower-env-with-stubs exprs))

(define (top-of occ)
  (let ([t (lookup-top env (e-name "Exprs" occ))])
    (unless t (error 'top-of "no top" occ))
    t))

(define (arity-of occ)
  (let ([how (topinfo-how (top-of occ))])
    (if (lower:known_fun? how) (lower:known_fun-arity how) 'unknown)))

(check-equal! "plus: arity 2" 2 (arity-of "plus"))
(check-equal! "plus: param reps" '(lifted lifted)
              (ir->datum (topinfo-param-reps (top-of "plus"))))
(check-equal! "castTo: the cobndr counts" 2 (arity-of "castTo"))
(check-equal! "castTo: param reps" '(zero lifted)
              (ir->datum (topinfo-param-reps (top-of "castTo"))))
(check-equal! "even and odd known" '(1 1) (list (arity-of "even") (arity-of "odd")))
(check-equal! "even: param reps" '(int) (ir->datum (topinfo-param-reps (top-of "even"))))
(check-equal! "seven: unknown" 'unknown (arity-of "seven"))
(check-equal! "plus: var evaluated" '(var (e "main" "Exprs" "plus") lifted #t)
              (ir->datum (topinfo-var (top-of "plus"))))
(check-equal! "seven: var not evaluated" '(var (e "main" "Exprs" "seven") lifted #f)
              (ir->datum (topinfo-var (top-of "seven"))))

(let ([cr (lookup-con env (ghc "GHC.Internal.Types" "I#"))])
  (check! "I#: a con" (and cr #t))
  (when cr
    (check-equal! "I#: arity 1" 1 (con-arity cr))
    (check-equal! "I#: reparg int" '(int) (ir->datum (con-arg-reps cr)))
    (check-equal! "I#: lazy" #f (con-strict? cr 0))))
(check-equal! "plus: not a con" #f (lookup-con env (e-name "Exprs" "plus")))
(check-equal! "l name: not a con" #f (lookup-con env (core:make-l "x" 0)))

(let ([id (ghc "GHC.Internal.Base" "id")])
  (check-equal! "id: vanilla" 'vanilla (ir->datum (extinfo-kind (lookup-ext env id))))
  (check-equal! "id: var" '(var (e "ghc-internal" "GHC.Internal.Base" "id") lifted #f)
                (ir->datum (var-of env id)))
  (check-equal! "id: unknown" #t (lower:unknown? (how-of env id))))
(check-equal! "+#: primop" 'primop
              (ir->datum (extinfo-kind (lookup-ext env (ghc "GHC.Internal.Prim" "+#")))))
(check-equal! "plus: how-of" 2
              (lower:known_fun-arity (how-of env (e-name "Exprs" "plus"))))
(check-error! "var-of: unknown e name"
              (lambda () (var-of env (e-name "Exprs" "nothere"))))

;; Is b the top bndr called occ in Exprs?
(define (named? occ b)
  (equal? (ir->datum (core:id-name b)) (list 'e "main" "Exprs" occ)))

;; The entry of the top occ.
(define (entry-of occ)
  (or (find (lambda (b)
              (match b
                [(core:nonrec bndr _) (named? occ bndr)]
                [(core:rec defs)
                 (exists (lambda (d) (named? occ (core:def-bndr d))) defs)]))
            (cf:vcore-binds exprs))
      (error 'entry-of "no entry" occ)))

;; The first fresh serial in the entry of occ.
(define (first-fresh occ)
  (begin-entry! env (entry-of occ))
  (match (ir:var-name (fresh! env "t" core:lifted #f))
    [(core:l _ serial) serial]
    [(core:e _ _ _) -1]))

;; plus binds x y wild a wild1 b (0 … 5). castTo's type has a forall
;; binder a (0) that is not counted, its lam a co x are 1 … 3. The rec
;; entry even/odd has n ds n ds (0 … 3).
(check-equal! "fresh after plus" 6 (first-fresh "plus"))
(check-equal! "fresh after castTo" 4 (first-fresh "castTo"))
(check-equal! "fresh after even/odd" 4 (first-fresh "even"))
(check-equal! "fresh after seven" 0 (first-fresh "seven"))
(begin-entry! env (entry-of "spin"))
(check-equal! "fresh counts up"
              '((l "a" 3) (l "b" 4))
              (let* ([a (fresh! env "a" core:lifted #f)]
                     [b (fresh! env "b" core:int #t)])
                (list (ir->datum (ir:var-name a)) (ir->datum (ir:var-name b)))))
(check-equal! "max-bndr-serial of a var" -1
              (max-bndr-serial (core:make-var (core:make-l "x" 7))))

;; Locals.
(let ([x (ir:make-var (core:make-l "x" 2) core:lifted #f)])
  (begin-entry! env (entry-of "spin"))
  (bind-local! env x lower:unknown)
  (check-equal! "local: var-of" (ir->datum x)
                (ir->datum (var-of env (core:make-l "x" 2))))
  (check-equal! "local: how-of" #t (lower:unknown? (how-of env (core:make-l "x" 2))))
  (check-error! "local: wrong occ" (lambda () (var-of env (core:make-l "y" 2))))
  (check-error! "local: bound twice" (lambda () (bind-local! env x lower:unknown)))
  (unbind-local! env x)
  (check-error! "local: unbound" (lambda () (var-of env (core:make-l "x" 2))))
  (check-error! "local: out of range" (lambda () (var-of env (core:make-l "x" 99))))
  ;; A binder past the vector grows it.
  (let ([z (ir:make-var (core:make-l "z" 40) core:int #t)])
    (bind-local! env z (lower:make-known_fun 1))
    (check-equal! "local: grown" 1
                  (lower:known_fun-arity (how-of env (core:make-l "z" 40))))
    (unbind-local! env z))
  ;; A local lambda: its param reps.
  (let ([g (ir:make-var (core:make-l "g" 5) core:lifted #t)])
    (bind-local-fun! env (int-id (core:make-l "g" 5)) g (list core:int core:lifted))
    (check-equal! "local fun: arity" 2
                  (lower:known_fun-arity (how-of env (core:make-l "g" 5))))
    (check-equal! "local fun: param reps" '(int lifted)
                  (ir->datum (param-reps-of env (core:make-l "g" 5))))
    (check-equal! "local fun: its TYPE" (ir->datum int-ty)
                  (ir->datum (type-of env (core:make-l "g" 5))))
    (unbind-local! env g)))

;; selector-class: the class of an own selector, from its dictsel mark
;; (golden Decls: classes Z, V, U and Sh).
(let ([denv (lower-env-with-stubs (read-ok "tests/core/golden/main/Decls.vcore"))])
  (define (class-of occ)
    (let ([c (selector-class denv (e-name "Decls" occ))])
      (if c (ir->datum c) 'none)))
  (check-equal! "selector-class: u" '(e "main" "Decls" "U") (class-of "u"))
  (check-equal! "selector-class: $p1Sh" '(e "main" "Decls" "Sh") (class-of "$p1Sh"))
  (check-equal! "selector-class: $p1V" '(e "main" "Decls" "V") (class-of "$p1V"))
  (check-equal! "selector-class: a class worker" 'none (class-of "C:U"))
  (check-equal! "selector-class: an l name" 'none
                (let ([c (selector-class denv (core:make-l "u" 0))]) (if c c 'none))))
;; type-rep of a forall: a type binder's has the body's rep, a coercion
;; binder's is lifted (a function of a zero-width arg).
(let* ([renv (lower-env-with-stubs (read-ok "tests/lower/reps.vcore"))]
       [int-hash (core:make-tcon (ghc "GHC.Internal.Prim" "Int#") '())]
       [ty-kind (core:make-tcon (ghc "GHC.Internal.Prim" "TYPE") '())]
       [over (lambda (b) (ir->datum (type-rep renv '() (core:make-forall b core:specified
                                                                        int-hash))))])
  (check-equal! "type-rep: forall of a tybndr" '(some int)
                (list 'some (over (core:make-tybndr (core:make-l "a" 0) ty-kind))))
  (check-equal! "type-rep: forall of a cobndr" '(some lifted)
                (list 'some (over (core:make-cobndr (core:make-l "c" 0) int-hash)))))
(check-equal! "param-reps-of: own top" '(zero lifted)
              (ir->datum (param-reps-of env (e-name "Exprs" "castTo"))))

;;; Fixtures

;; join-points on its own output changes nothing.
(define (idempotent! what m)
  (check-equal! (string-append what ": join-points again")
                (ir->datum (ir:module-binds m))
                (ir->datum (ir:module-binds (join-points m)))))

;; The IR lint's problems in the module m of v, as text.
(define (lint-lines v m)
  (map lint-problem->string (lint-ir (lint-env-with-stubs v) m)))

;; A datum of ir->datum with its reps spelled as Core prints them: a
;; tuple or sum rep is (tuple R …), not (tuple (R …)). No other IR
;; datum has the head tuple or sum.
(define (ir-datum->print-datum d)
  (cond
    [(and (pair? d) (memq (car d) '(tuple sum)) (pair? (cdr d)) (list? (cadr d))
          (null? (cddr d)))
     (cons (car d) (map ir-datum->print-datum (cadr d)))]
    [(pair? d) (map ir-datum->print-datum d)]
    [else d]))

;; Each top of m prints as text that reads back as its datum.
(define (prints-back! what m)
  (check-equal! (string-append what ": prints back")
                (map (lambda (t) (ir-datum->print-datum (ir->datum t)))
                     (ir:module-binds m))
                (map (lambda (t)
                       (read (open-string-input-port (print-fragment print-ir-top t))))
                     (ir:module-binds m))))

;; The lint and printer checks on the module m of v.
(define (lints-clean! what v m)
  (check-equal! (string-append what ": IR lint") '() (lint-lines v m))
  (prints-back! what m))

;; The IR module of a fixture. Also checks the fixture's decls as they
;; are, the IR lint, the printer, and that join-points is idempotent
;; on it.
(define (lowered-module path)
  (let* ([v (read-clean path)]
         [m (lower-with-stubs v)])
    (check-equal! (string-append path ": decls")
                  (ir->datum (cf:vcore-decls v)) (ir->datum (ir:module-decls m)))
    (lints-clean! path v m)
    (idempotent! path m)
    m))

;; The tops of a lowered fixture with no strings, as datums.
(define (lowered path)
  (let ([m (lowered-module path)])
    (check-equal! (string-append path ": strings") '() (ir:module-strings m))
    (map ir->datum (ir:module-binds m))))

(define (var-l occ n rep ev) (list 'var (list 'l occ n) rep ev))
;; A fun of one param.
(define (fun1 p body) (list 'fun (list p) body #f))
(define (use x) (list 'atom (list 'use x)))
;; eval y = x in y: the tail force.
(define (tail-force x y) (list 'eval y (use x) (use y)))
(define (top m occ ev) (list 'var (list 'e "main" m occ) 'lifted ev))
(define id-var '(var (e "ghc-internal" "GHC.Internal.Base" "id") lifted #f))

(define erasure (lowered "tests/lower/erasure.vcore"))

(check-equal! "erasure: castId"
              (list 'top (top "Erasure" "castId" #t)
                    (list 'fun (list (var-l "co" 2 'zero #t) (var-l "x" 3 'lifted #f))
                          (tail-force (var-l "x" 3 'lifted #f) (var-l "y" 4 'lifted #t))
                          #f))
              (list-ref erasure 0))
(check-equal! "erasure: castFun (peel through the cast)"
              (list 'top (top "Erasure" "castFun" #t)
                    (list 'fun (list (var-l "x" 0 'lifted #f))
                          (tail-force (var-l "x" 0 'lifted #f) (var-l "y" 1 'lifted #t))
                          #f))
              (list-ref erasure 1))
(check-equal! "erasure: pick (a lam in expression position)"
              (list 'top (top "Erasure" "pick" #t)
                    (list 'fun (list (var-l "x" 0 'lifted #f))
                          (list 'let (var-l "f" 3 'lifted #t)
                                (list 'fun (list (var-l "y" 2 'lifted #f))
                                      (tail-force (var-l "y" 2 'lifted #f)
                                                  (var-l "y" 4 'lifted #t))
                                      #f)
                                (use (var-l "f" 3 'lifted #t)))
                          #f))
              (list-ref erasure 2))
(check-equal! "erasure: tyLam (type binders only)"
              (list 'top (top "Erasure" "tyLam" #t)
                    (list 'fun (list (var-l "x" 0 'lifted #f))
                          (tail-force (var-l "x" 0 'lifted #f) (var-l "y" 2 'lifted #t))
                          #f))
              (list-ref erasure 3))
(check-equal! "erasure: coBody (a coarg body is void)"
              (list 'top (top "Erasure" "coBody" #t)
                    (list 'fun (list (var-l "x" 0 'lifted #f)) '(atom void) #f))
              (list-ref erasure 4))
(check-equal! "erasure: idAt (cast of a type app)"
              (list 'top (top "Erasure" "idAt" #t)
                    (list 'fun (list (var-l "x" 0 'lifted #f))
                          (tail-force id-var (var-l "y" 1 'lifted #t))
                          #f))
              (list-ref erasure 5))
(check-equal! "erasure: six tops" 6 (length erasure))

(define tail (lowered "tests/lower/tail.vcore"))

(check-equal! "tail: a lifted param is forced"
              (list 'top (top "Tail" "ident" #t)
                    (list 'fun (list (var-l "x" 0 'lifted #f))
                          (tail-force (var-l "x" 0 'lifted #f) (var-l "y" 1 'lifted #t))
                          #f))
              (list-ref tail 0))
(check-equal! "tail: an own fun is not forced"
              (list 'top (top "Tail" "self" #t)
                    (fun1 (var-l "u" 0 'lifted #f) (use (top "Tail" "ident" #t))))
              (list-ref tail 1))
(check-equal! "tail: an imported id is forced"
              (list 'top (top "Tail" "ext" #t)
                    (list 'fun (list (var-l "u" 0 'lifted #f))
                          (tail-force id-var (var-l "y" 1 'lifted #t))
                          #f))
              (list-ref tail 2))
(check-equal! "tail: an unlifted var is not forced"
              (list 'top (top "Tail" "unboxed" #t)
                    (fun1 (var-l "n" 0 'int #t) (use (var-l "n" 0 'int #t))))
              (list-ref tail 3))
(check-equal! "tail: an unlifted (not int) var is not forced"
              (list 'top (top "Tail" "array" #t)
                    (fun1 (var-l "a" 0 'unlifted #t) (use (var-l "a" 0 'unlifted #t))))
              (list-ref tail 4))
(check-equal! "tail: a literal is not forced"
              (list 'top (top "Tail" "one" #t)
                    (fun1 (var-l "u" 0 'lifted #f) '(atom (lit (num int 1)))))
              (list-ref tail 5))
(check-equal! "tail: a rec of lambdas is two funs"
              (list (list 'top (top "Tail" "f" #t)
                          (fun1 (var-l "x" 0 'lifted #f) (use (top "Tail" "g" #t))))
                    (list 'top (top "Tail" "g" #t)
                          (fun1 (var-l "x" 1 'lifted #f) (use (top "Tail" "f" #t)))))
              (list-tail tail 6))

(let ([m (lower-with-stubs (read-clean "tests/lower/tail.vcore"))])
  (check-equal! "module header" '("main" "Tail" 1 ())
                (list (ir:module-unit m) (ir:module-module m) (ir:module-level m)
                      (ir:module-exports m))))

(let ([decls (lowered "tests/lower/decls.vcore")])
  (check-equal! "decls: one top" 1 (length decls)))

;;; Applications, ANF, constructors

(define (fun ps body) (list 'fun ps body #f))
;; A fun with known_calls #t (Note [Known calls] in (vhc backend
;; join-points)).
(define (kfun ps body) (list 'fun ps body #t))
;; Joins: the label of the var x is its name.
(define (join-in x ps rhs body) (list 'join (cadr x) ps rhs body))
(define (joinrec-in jbs body) (list 'joinrec jbs body))
(define (jbind x ps rhs) (list 'jbind (cadr x) ps rhs))
(define (jump x . as) (list 'jump (cadr x) as))
(define (call f . as) (list 'call f as))
(define (apply-ir f . as) (list 'apply f as))
(define (let-in x rhs body) (list 'let x rhs body))
(define (eval-in x rhs body) (list 'eval x rhs body))
(define (thunk body) (list 'thunk body))
(define (con-ir name . as) (list 'con name as))
(define (pap-ir f . as) (list 'pap f as))
(define (u x) (list 'use x))
(define one-lit '(lit (num int 1)))
;; The Int# literal n.
(define (lit n) (list 'lit (list 'num 'int n)))

;; Checks that the i-th top of tops is the fun top occ of m with rhs.
(define (check-top! tops m i occ rhs)
  (check-equal! (string-append m ": " occ)
                (list 'top (top m occ #t) rhs)
                (list-ref tops i)))

;; Vars: lx lifted and not evaluated, lt lifted and evaluated, ix int.
;; u is an atom use.
(define (lx occ n) (var-l occ n 'lifted #f))
(define (lt occ n) (var-l occ n 'lifted #t))
(define (ix occ n) (var-l occ n 'int #t))

(define calls (lowered "tests/lower/calls.vcore"))
(let ([two (top "Calls" "two" #t)]
      [x0 (lx "x" 0)])
  (check-top! calls "Calls" 0 "two"
              (fun (list x0 (lx "y" 1)) (tail-force x0 (lt "y" 2))))
  (check-top! calls "Calls" 1 "sat" (fun (list x0) (call two (u x0) (u x0))))
  (check-top! calls "Calls" 2 "under"
              (fun (list x0) (let-in (lt "p" 1) (pap-ir two (u x0)) (use (lt "p" 1)))))
  (check-top! calls "Calls" 4 "over"
              (fun (list (lx "g" 0) (lx "x" 1))
                   (eval-in (lt "r" 2) (call (top "Calls" "idf" #t) (u (lx "g" 0)))
                            (apply-ir (lt "r" 2) (u (lx "x" 1))))))
  (check-top! calls "Calls" 5 "unk"
              (fun (list (lx "f" 0) (lx "x" 1))
                   (eval-in (lt "h" 2) (use (lx "f" 0))
                            (apply-ir (lt "h" 2) (u (lx "x" 1))))))
  (check-top! calls "Calls" 6 "ext"
              (fun (list x0)
                   (eval-in (lt "h" 1) (use id-var) (apply-ir (lt "h" 1) (u x0)))))
  (check-top! calls "Calls" 7 "beta"
              (fun (list x0)
                   (eval-in (lt "h" 4)
                            (let-in (lt "f" 2)
                                    (fun (list (lx "y" 1))
                                         (tail-force (lx "y" 1) (lt "y" 3)))
                                    (use (lt "f" 2)))
                            (apply-ir (lt "h" 4) (u x0)))))
  (check-top! calls "Calls" 9 "useCo"
              (fun (list x0) (call (top "Calls" "cto" #t) 'void (u x0))))
  (check-top! calls "Calls" 10 "castHead" (fun (list x0) (call two (u x0) (u x0))))
  (check-top! calls "Calls" 11 "tyHead" (fun (list x0) (call two (u x0) (u x0))))
  (check-equal! "Calls: twelve tops" 12 (length calls)))

(define anf (lowered "tests/lower/anf.vcore"))
(let ([two (top "Anf" "two" #t)]
      [x0 (lx "x" 0)]
      [id-apply (lambda (h x) (eval-in h (use id-var) (apply-ir h (u x))))])
  (check-top! anf "Anf" 1 "nested"
              (fun (list x0)
                   (let-in (lx "a" 1) (thunk (call two (u x0) (u x0)))
                           (call two (u (lx "a" 1)) (u x0)))))
  (check-top! anf "Anf" 2 "order"
              (fun (list x0)
                   (let-in (lx "a" 1) (thunk (call two (u x0) (u x0)))
                           (let-in (lx "a" 3) (thunk (id-apply (lt "h" 2) x0))
                                   (call two (u (lx "a" 1)) (u (lx "a" 3)))))))
  (check-top! anf "Anf" 3 "lamArg"
              (fun (list (lx "f" 0))
                   (eval-in (lt "h" 2) (use (lx "f" 0))
                            (let-in (lt "a" 4)
                                    (fun (list (lx "y" 1))
                                         (tail-force (lx "y" 1) (lt "y" 3)))
                                    (apply-ir (lt "h" 2) (u (lt "a" 4)))))))
  (check-top! anf "Anf" 5 "papArg"
              (fun (list x0)
                   (let-in (lt "a" 1) (pap-ir two (u x0))
                           (call (top "Anf" "app1" #t) (u (lt "a" 1)) (u x0)))))
  (check-top! anf "Anf" 8 "unl"
              (fun (list x0)
                   (eval-in (ix "a" 1) (call (top "Anf" "mk" #t) (u x0))
                            (call (top "Anf" "inc" #t) (u (ix "a" 1))))))
  (check-top! anf "Anf" 9 "castArg" (fun (list x0) (call two (u x0) (u x0))))
  (check-top! anf "Anf" 10 "deep"
              (fun (list x0)
                   (let-in (lx "a" 2) (thunk (id-apply (lt "h" 1) x0))
                           (call two (u (lx "a" 2)) (u x0)))))
  (let ([mk (top "Anf" "mk" #t)]
        [x1 (lx "x" 1)]
        [box-u '(var (e "ghc-internal" "GHC.Internal.Base" "boxU") lifted #f)])
    (check-top! anf "Anf" 11 "unkU"
                (fun (list (lx "f" 0) x1)
                     (eval-in (lt "h" 2) (use (lx "f" 0))
                              (eval-in (ix "a" 3) (call mk (u x1))
                                       (apply-ir (lt "h" 2) (u (ix "a" 3)))))))
    (check-top! anf "Anf" 12 "extU"
                (fun (list x0)
                     (eval-in (lt "h" 1) (use box-u)
                              (eval-in (ix "a" 2) (call mk (u x0))
                                       (apply-ir (lt "h" 1) (u (ix "a" 2)))))))
    (check-top! anf "Anf" 14 "overU"
                ;; The extra arg is bound before the call.
                (fun (list (lx "g" 0) x1)
                     (eval-in (ix "a" 2) (call mk (u x1))
                              (eval-in (lt "r" 3)
                                       (call (top "Anf" "pick" #t) (u (lx "g" 0)))
                                       (apply-ir (lt "r" 3) (u (ix "a" 2)))))))
    (check-top! anf "Anf" 15 "tyVar"
                (fun (list (lx "f" 2) (lx "g" 3) (lx "y" 4))
                     (eval-in (lt "h" 5) (use (lx "f" 2))
                              (let-in (lx "a" 7)
                                      (thunk (eval-in (lt "h" 6) (use (lx "g" 3))
                                                      (apply-ir (lt "h" 6)
                                                                (u (lx "y" 4)))))
                                      (apply-ir (lt "h" 5) (u (lx "a" 7))))))))
  (check-equal! "Anf: sixteen tops" 16 (length anf)))

(define cons-tops (lowered "tests/lower/cons.vcore"))
(let* ([x0 (lx "x" 0)]
       [y0 (lx "y" 0)]
       [y1 (lx "y" 1)]
       [con-name (lambda (occ) (list 'e "main" "Cons" occ))]
       [a-con (con-name "A")]
       [b-con (con-name "B")]
       [p-con (con-name "P")]
       [ihash '(e "ghc-internal" "GHC.Internal.Types" "I#")]
       [mk (top "Cons" "mk" #t)]
       [idT (top "Cons" "idT" #t)]
       [result (lambda (r rhs) (let-in r rhs (use r)))])
  (check-top! cons-tops "Cons" 3 "nullary"
              (fun (list (lx "u" 0)) (result (lt "r" 1) (con-ir a-con))))
  (check-top! cons-tops "Cons" 4 "lazyCon"
              (fun (list x0) (result (lt "r" 1) (con-ir b-con (u x0)))))
  (check-top! cons-tops "Cons" 5 "strictVar"
              (fun (list x0 y1)
                   (eval-in (lt "a" 2) (use x0)
                            (result (lt "r" 3) (con-ir p-con (u (lt "a" 2)) (u y1))))))
  (check-top! cons-tops "Cons" 6 "strictVal"
              (fun (list y0)
                   (let-in (lt "a" 1) (con-ir ihash one-lit)
                           (result (lt "r" 2) (con-ir p-con (u (lt "a" 1)) (u y0))))))
  (check-top! cons-tops "Cons" 7 "etaLazy"
              (fun (list (lx "u" 0))
                   (result (lt "f" 3)
                           (fun (list (lx "eta" 1))
                                (result (lt "r" 2) (con-ir b-con (u (lx "eta" 1))))))))
  (check-top! cons-tops "Cons" 8 "etaStrict"
              (fun (list x0)
                   (result (lt "f" 4)
                           (fun (list (lx "eta" 1))
                                (eval-in (lt "a" 2) (use x0)
                                         (result (lt "r" 3)
                                                 (con-ir p-con (u (lt "a" 2))
                                                         (u (lx "eta" 1)))))))))
  (check-top! cons-tops "Cons" 9 "boxed"
              (fun (list (ix "n" 0)) (result (lt "r" 1) (con-ir ihash (u (ix "n" 0))))))
  (check-top! cons-tops "Cons" 10 "boxCall"
              (fun (list x0)
                   (eval-in (ix "a" 1) (call mk (u x0))
                            (result (lt "r" 2) (con-ir ihash (u (ix "a" 1)))))))
  (check-top! cons-tops "Cons" 11 "conArg"
              (fun (list x0)
                   (let-in (lt "a" 1) (con-ir b-con (u x0)) (call idT (u (lt "a" 1))))))
  (check-top! cons-tops "Cons" 12 "strictArg"
              (fun (list x0 y1)
                   (let-in (lx "a" 4)
                           (thunk (eval-in (lt "a" 2) (use x0)
                                           (result (lt "r" 3)
                                                   (con-ir p-con (u (lt "a" 2)) (u y1)))))
                           (call idT (u (lx "a" 4))))))
  (check-top! cons-tops "Cons" 13 "strictNested"
              (fun (list y0)
                   (let-in (lt "a" 1) (con-ir ihash one-lit)
                           (let-in (lt "a" 2) (con-ir p-con (u (lt "a" 1)) (u y0))
                                   (call idT (u (lt "a" 2)))))))
  (check-top! cons-tops "Cons" 14 "etaArg"
              (fun (list x0)
                   (let-in (lt "a" 3)
                           (fun (list (lx "eta" 1))
                                (result (lt "r" 2) (con-ir b-con (u (lx "eta" 1)))))
                           (call (top "Cons" "apT" #t) (u (lt "a" 3)) (u x0)))))
  (check-top! cons-tops "Cons" 15 "boxArg"
              (fun (list x0)
                   (eval-in (lt "h" 1) (use id-var)
                            (let-in (lx "a" 4)
                                    (thunk (eval-in (ix "a" 2) (call mk (u x0))
                                                    (result
                                                     (lt "r" 3)
                                                     (con-ir ihash (u (ix "a" 2))))))
                                    (apply-ir (lt "h" 1) (u (lx "a" 4)))))))
  (check-top! cons-tops "Cons" 16 "nullArg"
              (fun (list (lx "u" 0))
                   (let-in (lt "a" 1) (con-ir a-con) (call idT (u (lt "a" 1))))))
  (check-equal! "Cons: seventeen tops" 17 (length cons-tops)))

;; Reps from types and decls.
(define reps (lowered "tests/lower/reps.vcore"))
(let* ([ux (lambda (occ n) (var-l occ n 'unlifted #t))]
       [mk-u '(e "main" "Reps" "MkU")])
  (check-top! reps "Reps" 0 "useSt"
              (fun (list (lx "k" 2) (lx "g" 3) (var-l "t" 4 'zero #t))
                   (eval-in (lt "h" 5) (use (lx "k" 2))
                            (eval-in (var-l "a" 7 'zero #t)
                                     (eval-in (lt "h" 6) (use (lx "g" 3))
                                              (apply-ir (lt "h" 6)
                                                        (u (var-l "t" 4 'zero #t))))
                                     (apply-ir (lt "h" 5) (u (var-l "a" 7 'zero #t)))))))
  (check-top! reps "Reps" 1 "fam"
              (fun (list (lx "k" 0) (lx "m" 1) (lx "x" 2))
                   (eval-in (lt "h" 3) (use (lx "k" 0))
                            (let-in (lx "a" 5)
                                    (thunk (eval-in (lt "h" 4) (use (lx "m" 1))
                                                    (apply-ir (lt "h" 4) (u (lx "x" 2)))))
                                    (apply-ir (lt "h" 3) (u (lx "a" 5)))))))
  (check-top! reps "Reps" 2 "unl"
              (fun (list (lx "k" 0) (lx "x" 1))
                   (eval-in (lt "h" 2) (use (lx "k" 0))
                            (eval-in (ux "a" 4)
                                     (let-in (ux "r" 3) (con-ir mk-u (u (lx "x" 1)))
                                             (use (ux "r" 3)))
                                     (apply-ir (lt "h" 2) (u (ux "a" 4)))))))
  (check-top! reps "Reps" 3 "unlB"
              (fun (list (lx "x" 0))
                   (eval-in (lt "h" 3)
                            (let-in (lt "f" 2) (fun (list (ux "z" 1)) (use (ux "z" 1)))
                                    (use (lt "f" 2)))
                            (eval-in (ux "a" 5)
                                     (let-in (ux "r" 4) (con-ir mk-u (u (lx "x" 0)))
                                             (use (ux "r" 4)))
                                     (apply-ir (lt "h" 3) (u (ux "a" 5)))))))
  (check-equal! "Reps: four tops" 4 (length reps)))

;;; Errors

;; exprs.vcore with binds instead of its own.
(define (with-binds binds) (cf:vcore-with-binds exprs binds))

;; A top t = \(x :: Int) -> body, x of rep.
(define (lam-top body rep)
  (core:make-nonrec (core:make-id (e-name "Exprs" "t") int-ty core:lifted #f)
                    (core:make-lam (list (core:make-id (core:make-l "x" 0) int-ty rep #f))
                                   body)))

(define (lam-message body)
  (lower-message (with-binds (list (lam-top body core:lifted)))))

(define x-var (core:make-var (core:make-l "x" 0)))
(define (ghc-var m occ) (core:make-var (ghc m occ)))

;; plus has a primop in a case, then I# of it. exprs.vcore's Int has
;; kind Type (a synonym: real Core expands it), so I#'s rep is unknown.
(check-equal! "plus (I# of a kind that gives no rep)"
              "unsupported in M2: con of a type whose kind gives no rep"
              (lower-message (with-binds (list (entry-of "plus")))))
;; try-lower-vcore gives the index of the entry it is in, a rec entry
;; counted once.
(let* ([id-lam (core:make-lam (list (int-id (core:make-l "x" 0))) x-var)]
       [ok (lambda (occ) (core:make-nonrec (int-id (e-name "Exprs" occ)) id-lam))]
       [plus (entry-of "plus")]
       [plus-def (match plus
                   [(core:nonrec bndr rhs) (core:make-def bndr rhs)]
                   [(core:rec defs) (car defs)])]
       [result (lambda (binds)
                 (match (try-lower-with-stubs (with-binds binds))
                   [(lower:lowered m) (list 'lowered (length (ir:module-binds m)))]
                   [(lower:unsupported k message) (list 'unsupported k message)]))]
       [msg "unsupported in M2: con of a type whose kind gives no rep"])
  (check-equal! "try-lower-vcore: lowered" '(lowered 2) (result (list (ok "a") (ok "b"))))
  (check-equal! "try-lower-vcore: first entry" (list 'unsupported 0 msg)
                (result (list plus (ok "a"))))
  (check-equal! "try-lower-vcore: second entry" (list 'unsupported 1 msg)
                (result (list (ok "a") plus (ok "b"))))
  (check-equal! "try-lower-vcore: in a rec entry" (list 'unsupported 2 msg)
                (result (list (ok "a") (ok "b")
                              (core:make-rec
                               (list (core:make-def (int-id (e-name "Exprs" "c")) id-lam)
                                     plus-def)))))
  (check-equal! "try-lower-vcore: other raises go through"
                "worker applied to too many args"
                (guard (c [(message-condition? c) (condition-message c)])
                  (let ([i-hash (ghc-var "GHC.Internal.Types" "I#")])
                    (result (list (lam-top (core:make-app i-hash (list x-var x-var))
                                           core:lifted)))))))
;; f :: b, b of no known kind: f (f x) has no rep for its arg.
(let* ([f (core:make-l "f" 1)]
       [b (core:make-tv (core:make-l "b" 9))]
       [body (core:make-app (core:make-var f)
                            (list (core:make-app (core:make-var f) (list x-var))))]
       [t (core:make-nonrec
           (core:make-id (e-name "Exprs" "t") int-ty core:lifted #f)
           (core:make-lam (list (int-id (core:make-l "x" 0))
                                (core:make-id f b core:lifted #f))
                          body))])
  (check-equal! "arg of unknown rep" "arg of unknown rep"
                (lower-message (with-binds (list t)))))
(check-equal! "worker applied to too many args" "worker applied to too many args"
              (lam-message (core:make-app (ghc-var "GHC.Internal.Types" "I#")
                                          (list x-var x-var))))
;; newtype N = MkN Int and data T = A: Lint rejects newtype workers
;; and acons, but lowering erases them like a unary class's
;; (Note [Unary class magic]).
(let* ([n (e-name "Exprs" "N")]
       [mk (e-name "Exprs" "MkN")]
       [a (e-name "Exprs" "A")]
       [kind (core:make-tcon (ghc "GHC.Internal.Prim" "TYPE")
                             (list (core:make-tprom
                                    (ghc "GHC.Internal.Types" "BoxedRep")
                                    (list (core:make-tprom
                                           (ghc "GHC.Internal.Types" "Lifted") '())))))]
       [t-ty (core:make-tcon (e-name "Exprs" "T") '())]
       [c (core:make-con mk 1 '() '() '() int-ty mk
                         (list (core:make-reparg int-ty core:lifted #f)) #f)]
       [d (core:make-newtype n '() kind c (e-name "Exprs" "N:N"))]
       [t (core:make-data (e-name "Exprs" "T") '() kind
                          (list (core:make-con a 1 '() '() '() t-ty a '() #f)))]
       [v (cf:vcore-with-decls exprs (list d t))]
       [x0 (var-l "x" 0 'lifted #f)]
       [tops (lambda (binds)
               (map ir->datum
                    (ir:module-binds (lower-with-stubs (cf:vcore-with-binds v binds)))))]
       [t-top (lambda (rhs)
                (list (list 'top '(var (e "main" "Exprs" "t") lifted #t) rhs)))])
  (check-equal! "newtype worker: its arg"
                (t-top (list 'fun (list x0) (tail-force x0 (var-l "y" 1 'lifted #t)) #f))
                (tops (list (lam-top (core:make-app (core:make-var mk) (list x-var))
                                     core:lifted))))
  ;; case x of w { MkN y -> y }: w and y are aliases of x.
  (check-equal! "newtype acon: lazy, no case"
                (t-top (list 'fun (list x0) (tail-force x0 (var-l "y" 3 'lifted #t)) #f))
                (tops (list (lam-top
                             (core:make-case
                              x-var (int-id (core:make-l "w" 1)) int-ty
                              (list (core:make-alt (core:make-acon mk)
                                                   (list (int-id (core:make-l "y" 2)))
                                                   (core:make-var (core:make-l "y" 2)))))
                             core:lifted))))
  ;; x = MkN A: a static top con A, and static_con A in the iface
  ;; (core-iface's erased rule).
  (let* ([x (core:make-nonrec (core:make-id (e-name "Exprs" "x") int-ty core:lifted #f)
                              (core:make-app (core:make-var mk)
                                             (list (core:make-var a))))]
         [w (cf:vcore-with-binds v (list x))])
    (check-equal! "newtype static top: con A"
                  (list (list 'top '(var (e "main" "Exprs" "x") lifted #t)
                              '(con (e "main" "Exprs" "A") ())))
                  (tops (list x)))
    (check-equal! "newtype static top: static_con A in the iface"
                  '(static_con (e "main" "Exprs" "A"))
                  (ir->datum (iface:binder-kind
                              (car (iface:iface-binders (vcore->iface w 0 0))))))))
;; A nonrec top t = \x -> t x is a selector with no dictsel mark: it
;; would loop, so it raises. A rec one is a user's loop, as in GHC.
(let ([self (core:make-app (core:make-var (e-name "Exprs" "t")) (list x-var))])
  (check-equal! "nonrec self call" "selector without a dictsel mark" (lam-message self))
  (check-equal! "rec self call" "no error"
                (lower-message
                 (with-binds
                  (list (core:make-rec
                         (list (core:make-def
                                (int-id (e-name "Exprs" "t"))
                                (core:make-lam (list (int-id (core:make-l "x" 0)))
                                               self)))))))))
;; A class op extid whose class has no decl raises when applied.
(let* ([op (ghc "GHC.Internal.Base" "orph")]
       [ty (core:make-arrow core:ct core:many
                            (core:make-tcon (ghc "GHC.Internal.Base" "Orph")
                                            (list int-ty))
                            int-ty)]
       [x (core:make-extid op ty core:lifted core:classop)]
       [v (cf:vcore-with-extids exprs (cons x (cf:vcore-extids exprs)))])
  (check-equal! "orphan class op applied" "class op of a class with no decl"
                (lower-message
                 (cf:vcore-with-binds
                  v (list (lam-top (core:make-app (core:make-var op) (list x-var))
                                   core:lifted))))))
;; A worker extid with no con whose result tycon is no prim decl (Int):
;; no unboxed worker either, a bug.
(let* ([name (ghc "GHC.Internal.Types" "(##)")]
       [x (core:make-extid name int-ty core:zero core:worker)]
       [v (cf:vcore-with-extids exprs (cons x (cf:vcore-extids exprs)))])
  (check-equal! "worker with no con" "worker with no constructor"
                (lower-message
                 (cf:vcore-with-binds
                  v (list (lam-top (core:make-var name) core:lifted))))))
;; A local rec of a non-lambda lowers (Note [Recursive lets]): y = y
;; is a thunk.
(check-equal! "local rec with a non-lambda" "no error"
              (lam-message (core:make-let
                            (core:make-rec
                             (list (core:make-def (int-id (core:make-l "y" 1))
                                                  (core:make-var (core:make-l "y" 1)))))
                            x-var)))
;; case x of w { alt }, w an Int.
(define (case-message alt)
  (lam-message (core:make-case x-var (int-id (core:make-l "w" 1)) int-ty (list alt))))
;; GHC makes no string alit (D192 (3)): unsupported in M2, no task lowers it.
(check-equal! "string alit" "unsupported in M2: string alit"
              (case-message (core:make-alt (core:make-alit
                                            (core:make-string (string->utf8 "hi")))
                                           '() x-var)))
(check-equal! "acon with no con" "acon with no con"
              (case-message
               (core:make-alt (core:make-acon (ghc "GHC.Internal.Types" "(##)"))
                              '() x-var)))
(check-equal! "primop use" "no error" (lam-message (ghc-var "GHC.Internal.Prim" "+#")))
(check-equal! "primop app" "no error"
              (lam-message (core:make-app (ghc-var "GHC.Internal.Prim" "+#")
                                          (list x-var x-var))))
(check-equal! "Prim id" "no error"
              (lam-message (ghc-var "GHC.Internal.Prim" "realWorld#")))
(check-equal! "fcall" "no error" (lower-message (with-binds (list (entry-of "sinD")))))
;; \x -> "hi"#: a str atom, and the module's strings.
(let ([m (lower-with-stubs (with-binds (list (lam-top (core:make-lit
                                                  (core:make-string (string->utf8 "hi")))
                                                 core:lifted))))])
  (check-equal! "string literal"
                (list (list 'top '(var (e "main" "Exprs" "t") lifted #t)
                            (fun1 (var-l "x" 0 'lifted #f) '(atom (str 0)))))
                (map ir->datum (ir:module-binds m)))
  (check-equal! "string literal: strings" (list (string->utf8 "hi"))
                (ir:module-strings m)))
;; \x -> &foo: a lit atom (S05.T01c).
(check-equal! "label literal"
              (list (list 'top '(var (e "main" "Exprs" "t") lifted #t)
                          (fun1 (var-l "x" 0 'lifted #f)
                                '(atom (lit (label "foo" isfunction))))))
              (map ir->datum
                   (ir:module-binds
                    (lower-with-stubs
                     (with-binds (list (lam-top (core:make-lit
                                                 (core:make-label "foo" core:isfunction))
                                                core:lifted)))))))
;; \x -> 5 (a bignat): a lit atom.
(check-equal! "bignat literal"
              (list (list 'top '(var (e "main" "Exprs" "t") lifted #t)
                          (fun1 (var-l "x" 0 'lifted #f) '(atom (lit (bignat 5))))))
              (map ir->datum
                   (ir:module-binds
                    (lower-with-stubs (with-binds (list (lam-top (core:make-lit
                                                             (core:make-bignat 5))
                                                            core:lifted)))))))
;; A non-lifted top that is not a string literal is a bug.
(let ([int-top (lambda (lit)
                 (with-binds
                  (list (core:make-nonrec
                         (core:make-id (e-name "Exprs" "t") int-ty core:int #f)
                         (core:make-lit lit)))))])
  (check-equal! "int top" "non-lifted top that is not a string"
                (lower-message (int-top (core:make-num core:int 0))))
  (check-equal! "string top of rep int" "string top that is not addr"
                (lower-message (int-top (core:make-string (string->utf8 "a"))))))
;; \(x :: (# Int# #)) -> x: a param per leaf, x returned as values.
(check-equal! "tuple binder"
              (list (list 'top '(var (e "main" "Exprs" "t") lifted #t)
                          (fun1 (var-l "x" 1 'int #t)
                                (list 'values (list (u (var-l "x" 1 'int #t)))))))
              (map ir->datum
                   (ir:module-binds
                    (lower-with-stubs
                     (with-binds
                      (list (lam-top x-var (core:make-tuple (list core:int)))))))))
;; \(x :: (# Int | … #)) -> x: a param per slot, x returned as values.
(check-equal! "sum binder"
              (list (list 'top '(var (e "main" "Exprs" "t") lifted #t)
                          (fun (list (var-l "x" 1 'word #t) (var-l "x" 2 'lifted #f))
                               (list 'values (list (u (var-l "x" 1 'word #t))
                                                   (u (var-l "x" 2 'lifted #f)))))))
              (map ir->datum
                   (ir:module-binds
                    (lower-with-stubs
                     (with-binds
                      (list (lam-top x-var
                                     (core:make-sum (list core:word core:lifted)))))))))
;; rec t = t: a CAF that forces itself (<<loop>> at run time, as GHC).
(let ([t (top "Exprs" "t" #f)])
  (check-equal! "top rec t = t"
                (list (list 'top t (thunk (tail-force t (lt "y" 0)))))
                (map ir->datum
                     (ir:module-binds
                      (lower-with-stubs
                       (with-binds
                        (list (core:make-rec
                               (list (core:make-def (int-id (e-name "Exprs" "t"))
                                                    (core:make-var
                                                     (e-name "Exprs" "t"))))))))))))

;;; Lets, letrec, case, tops

(define bindings (lowered "tests/lower/bindings.vcore"))
(let* ([m "Bindings"]
       [two (top m "two" #t)]
       [x0 (lx "x" 0)]
       [con-name (lambda (occ) (list 'e "main" m occ))]
       [ihash '(e "ghc-internal" "GHC.Internal.Types" "I#")]
       [caf (top m "caf" #f)]
       [static (lambda (occ rhs) (list 'top (top m occ #t) rhs))])
  (check-top! bindings m 2 "alias" (fun (list x0) (tail-force x0 (lt "y" 2))))
  (check-top! bindings m 3 "unlEval"
              (fun (list x0)
                   (eval-in (ix "n" 1) (call (top m "mk" #t) (u x0))
                            (let-in (lt "r" 2) (con-ir ihash (u (ix "n" 1)))
                                    (use (lt "r" 2))))))
  (check-top! bindings m 4 "aliasFun" (fun (list x0) (call two (u x0) (u x0))))
  (check-top! bindings m 5 "aliasPap"
              (fun (list x0) (let-in (lt "h" 2) (pap-ir two (u x0)) (use (lt "h" 2)))))
  ;; f is only tail-called: a join.
  (check-top! bindings m 6 "letFun"
              (fun (list x0)
                   (join-in (lt "f" 1) (list (lx "y" 2))
                            (tail-force (lx "y" 2) (lt "y" 3))
                            (jump (lt "f" 1) (u x0)))))
  (check-top! bindings m 7 "letCon"
              (fun (list x0)
                   (let-in (lt "c" 1) (con-ir (con-name "B") (u x0)) (use (lt "c" 1)))))
  (check-top! bindings m 8 "letFloat"
              (fun (list x0)
                   (let-in (lt "a" 2) (con-ir ihash one-lit)
                           (let-in (lt "c" 1)
                                   (con-ir (con-name "P") (u (lt "a" 2)) (u x0))
                                   (use (lt "c" 1))))))
  ;; c's thunk is only forced in tail: a nullary join.
  (check-top! bindings m 9 "letStrict"
              (fun (list x0 (lx "y" 1))
                   (join-in (lx "c" 2) '()
                            (eval-in (lt "a" 3) (use x0)
                                     (let-in (lt "r" 4)
                                             (con-ir (con-name "P") (u (lt "a" 3))
                                                     (u (lx "y" 1)))
                                             (use (lt "r" 4))))
                            (jump (lx "c" 2)))))
  (check-top! bindings m 10 "letPap"
              (fun (list x0) (let-in (lt "p" 1) (pap-ir two (u x0)) (use (lt "p" 1)))))
  (check-top! bindings m 11 "letThunk"
              (fun (list x0)
                   (join-in (lx "t" 1) '() (call two (u x0) (u x0)) (jump (lx "t" 1)))))
  (check-top! bindings m 12 "letArg"
              (fun (list x0)
                   (let-in (lx "a" 3) (thunk (tail-force x0 (lt "y" 2)))
                           (call two (u (lx "a" 3)) (u x0)))))
  ;; f's only use is the over-applied call: known_calls #t.
  (check-top! bindings m 14 "letOver"
              (fun (list x0)
                   (let-in (lt "f" 1)
                           (kfun (list (lx "g" 2)) (tail-force (lx "g" 2) (lt "y" 4)))
                           (eval-in (ix "a" 7)
                                    (eval-in (lt "h" 6)
                                             (let-in (lt "f" 5)
                                                     (fun (list (lx "z" 3))
                                                          (list 'atom one-lit))
                                                     (use (lt "f" 5)))
                                             (apply-ir (lt "h" 6) (u x0)))
                                    (eval-in (lt "r" 8)
                                             (call (lt "f" 1) (u (top m "box" #t)))
                                             (apply-ir (lt "r" 8) (u (ix "a" 7))))))))
  (check-equal! "Bindings: caf"
                (list 'top caf
                      (thunk (let-in (lt "a" 0) (con-ir ihash one-lit)
                                     (let-in (lt "a" 1) (con-ir ihash one-lit)
                                             (call two (u (lt "a" 0)) (u (lt "a" 1)))))))
                (list-ref bindings 15))
  ;; D123 on an own CAF.
  (check-top! bindings m 16 "useCaf" (fun (list (lx "u" 0)) (tail-force caf (lt "y" 1))))
  (check-equal! "Bindings: sFwd (a static top later in the file)"
                (static "sFwd" (con-ir (con-name "P") (u (top m "sI" #t)) (u caf)))
                (list-ref bindings 17))
  (check-equal! "Bindings: sI" (static "sI" (con-ir ihash one-lit))
                (list-ref bindings 18))
  (check-equal! "Bindings: sA" (static "sA" (con-ir (con-name "A")))
                (list-ref bindings 19))
  (check-equal! "Bindings: sB" (static "sB" (con-ir (con-name "B") (u caf)))
                (list-ref bindings 20))
  (check-equal! "Bindings: sCaf (a CAF in a strict field)"
                (list 'top (top m "sCaf" #f)
                      (thunk (eval-in (lt "a" 0) (use caf)
                                      (let-in (lt "r" 1)
                                              (con-ir (con-name "P")
                                                      (u (lt "a" 0)) (u caf))
                                              (use (lt "r" 1))))))
                (list-ref bindings 21))
  (check-equal! "Bindings: sNull (a con arg)"
                (list 'top (top m "sNull" #f)
                      (thunk (let-in (lt "a" 0) (con-ir (con-name "A"))
                                     (let-in (lt "r" 1)
                                             (con-ir (con-name "B") (u (lt "a" 0)))
                                             (use (lt "r" 1))))))
                (list-ref bindings 22))
  ;; A static pap: its var is evaluated.
  (check-equal! "Bindings: sPap" (list 'top (top m "sPap" #t) (pap-ir two (u caf)))
                (list-ref bindings 23))
  (check-top! bindings m 24 "useS" (fun (list (lx "u" 0)) (use (top m "sFwd" #t))))
  (check-equal! "Bindings: 25 tops" 25 (length bindings)))

(define letrec-tops (lowered "tests/lower/letrec.vcore"))
(let* ([m "Letrec"]
       [x0 (lx "x" 0)]
       [rec-in (lambda (binds body) (list 'letrec binds body))]
       [bind (lambda (x rhs) (list 'bind x rhs))]
       ;; \p -> f p, f a known fun.
       [call-fun (lambda (p f) (fun (list p) (call f (u p))))]
       [go (lt "go" 1)]
       [f1 (lt "f" 1)]
       [g3 (lt "g" 3)]
       [h1 (lt "h" 1)])
  ;; Only tail calls: joinrecs.
  (check-top! letrec-tops m 0 "loop"
              (fun (list x0)
                   (joinrec-in (list (jbind go (list (lx "n" 2))
                                            (jump go (u (lx "n" 2)))))
                               (jump go (u x0)))))
  (check-top! letrec-tops m 1 "mutual"
              (fun (list x0)
                   (joinrec-in (list (jbind f1 (list (lx "y" 2))
                                            (jump g3 (u (lx "y" 2))))
                                     (jbind g3 (list (lx "z" 4))
                                            (jump f1 (u (lx "z" 4)))))
                               (jump f1 (u x0)))))
  (check-top! letrec-tops m 2 "recPap"
              (fun (list x0)
                   (rec-in (list (bind h1 (fun (list (lx "y" 2) (lx "z" 3))
                                               (call h1 (u (lx "y" 2)) (u (lx "z" 3))))))
                           (let-in (lt "p" 4) (pap-ir h1 (u x0)) (use (lt "p" 4))))))
  (check-top! letrec-tops m 3 "recVal"
              (fun (list (lx "u" 0))
                   (rec-in (list (bind go (fun (list (lx "y" 2))
                                               (tail-force (lx "y" 2) (lt "y" 3)))))
                           (use go))))
  (check-equal! "Letrec: 27 tops" 27 (length letrec-tops)))

;; Mixed local recs (Note [Recursive lets] in (vhc backend lower)):
;; values, thunks and funs in one letrec, a value's let floats in the
;; group; join-points makes no joinrec of them.
(let* ([m "Letrec"]
       [x0 (lx "x" 0)]
       [y0 (ix "y" 0)]
       [rec-in (lambda (binds body) (list 'letrec binds body))]
       [bind (lambda (x rhs) (list 'bind x rhs))]
       [cons-con '(e "ghc-internal" "GHC.Internal.Types" ":")]
       [ihash '(e "ghc-internal" "GHC.Internal.Types" "I#")]
       [w-con '(e "main" "Letrec" "W")]
       ;; eval a = y +# 1# in body
       [plus1 (lambda (a body)
                (eval-in a (list 'prim '(primop "+#") (list (u y0) (lit 1)) 'no_effect #f)
                         body))]
       [known-fun (lambda (ps body) (list 'fun ps body #t))])
  ;; let rec xs = 1 : xs in xs: I# 1# is a float of the group.
  (check-top! letrec-tops m 5 "cyc"
              (fun (list x0)
                   (rec-in (list (bind (lt "a" 2) (con-ir ihash (lit 1)))
                                 (bind (lt "xs" 1)
                                       (con-ir cons-con (u (lt "a" 2)) (u (lt "xs" 1)))))
                           (use (lt "xs" 1)))))
  ;; Two thunks. a is only tail-forced in the body, but a group thunk
  ;; is no join.
  (check-top! letrec-tops m 6 "mutT"
              (fun (list x0)
                   (rec-in (list (bind (lx "a" 1)
                                       (thunk (call (top m "idI" #t) (u (lx "b" 2)))))
                                 (bind (lx "b" 2)
                                       (thunk (call (top m "idI" #t) (u (lx "a" 1))))))
                           (tail-force (lx "a" 1) (lt "y" 3)))))
  ;; A con, a thunk and a fun: no joinrec. g is called only in the
  ;; thunk t: known_calls #t.
  (check-top! letrec-tops m 7 "mix"
              (fun (list x0)
                   (rec-in (list (bind (lt "ys" 1)
                                       (con-ir cons-con (u (lx "t" 2)) (u (lt "ys" 1))))
                                 (bind (lx "t" 2) (thunk (call (lt "g" 3) (u x0))))
                                 (bind (lt "g" 3)
                                       (known-fun (list (lx "z" 4))
                                               (tail-force (lx "t" 2) (lt "y" 5)))))
                           (use (lt "ys" 1)))))
  ;; A rec alias: a thunk of b, b evaluated, so no force in it.
  (check-top! letrec-tops m 8 "ra"
              (fun (list x0)
                   (rec-in (list (bind (lx "a" 1) (thunk (use (lt "b" 2))))
                                 (bind (lt "b" 2)
                                       (con-ir cons-con (u x0) (u (lx "a" 1)))))
                           (tail-force (lx "a" 1) (lt "y" 3)))))
  ;; s = s: a thunk that forces itself (<<loop>>).
  (check-top! letrec-tops m 9 "self"
              (fun (list x0)
                   (rec-in (list (bind (lx "s" 1)
                                       (thunk (tail-force (lx "s" 1) (lt "y" 2)))))
                           (tail-force (lx "s" 1) (lt "y" 3)))))
  ;; The inner I# (y +# 1#) needs an eval: a thunk float, the eval in
  ;; it. The body's let has the usual rules: an eval float, then a con.
  (check-top! letrec-tops m 10 "inc1"
              (fun (list y0)
                   (rec-in (list (bind (lx "a" 5)
                                       (thunk (plus1 (ix "a" 3)
                                                     (let-in (lt "r" 4)
                                                             (con-ir ihash (u (ix "a" 3)))
                                                             (use (lt "r" 4))))))
                                 (bind (lt "xs" 1)
                                       (con-ir cons-con (u (lx "a" 5)) (u (lt "xs" 1)))))
                           (plus1 (ix "a" 6)
                                  (let-in (lt "n" 2) (con-ir ihash (u (ix "a" 6)))
                                          (let-in (lt "r" 7)
                                                  (con-ir cons-con (u (lt "n" 2))
                                                          (u (lt "xs" 1)))
                                                  (use (lt "r" 7))))))))
  ;; A lambda in a value def: its body has the usual rules (the mode
  ;; does not leak), so its let is a con after an eval.
  (check-top! letrec-tops m 11 "lamv"
              (fun (list y0)
                   (rec-in (list (bind (lt "a" 5)
                                       (fun (list (lx "z" 2))
                                            (plus1 (ix "a" 4)
                                                   (let-in (lt "w" 3)
                                                           (con-ir ihash (u (ix "a" 4)))
                                                           (use (lt "w" 3))))))
                                 (bind (lt "fs" 1)
                                       (con-ir cons-con (u (lt "a" 5)) (u (lt "fs" 1)))))
                           (use (lt "fs" 1)))))
  ;; w = W ws, W strict: a strict field takes no group def, so w is a
  ;; thunk. It is only tail-forced in the body, and stays a thunk.
  (check-top! letrec-tops m 12 "st"
              (fun (list x0)
                   (rec-in (list (bind (lt "ws" 1)
                                       (con-ir cons-con (u (lx "w" 2)) (u (lt "ws" 1))))
                                 (bind (lx "w" 2)
                                       (thunk (let-in (lt "r" 3)
                                                      (con-ir w-con (u (lt "ws" 1)))
                                                      (use (lt "r" 3))))))
                           (tail-force (lx "w" 2) (lt "y" 4)))))
  ;; ws = W ws : ws: the inner W would hold ws in a strict field, so
  ;; it is a thunk float, though ws is evaluated when it lowers.
  (check-top! letrec-tops m 13 "nst"
              (fun (list x0)
                   (rec-in (list (bind (lx "a" 3)
                                       (thunk (let-in (lt "r" 2)
                                                      (con-ir w-con (u (lt "ws" 1)))
                                                      (use (lt "r" 2)))))
                                 (bind (lt "ws" 1)
                                       (con-ir cons-con (u (lx "a" 3)) (u (lt "ws" 1)))))
                           (use (lt "ws" 1)))))
  ;; h is a con arg: it escapes, known_calls #f, no join.
  (check-top! letrec-tops m 14 "esc"
              (fun (list x0)
                   (rec-in (list (bind (lt "h" 1)
                                       (fun (list (lx "z" 2))
                                            (call (lt "h" 1) (u (lx "z" 2)))))
                                 (bind (lt "ps" 3)
                                       (con-ir cons-con (u (lt "h" 1)) (u (lt "ps" 3)))))
                           (use (lt "ps" 3)))))
  ;; From the T06c review's probes.
  (let* ([nil-con '(e "ghc-internal" "GHC.Internal.Types" "[]")]
         [r-con '(e "main" "Letrec" "R")]
         [q-con '(e "main" "Letrec" "Q")]
         [v-con '(e "main" "Letrec" "V")]
         [g2 (top m "g2" #t)]
         [w (lambda (occ n) (var-l occ n 'word #t))]
         ;; con : [use a, use b]
         [cons-of (lambda (a b) (con-ir cons-con (u a) (u b)))]
         ;; letrec ys = con : [use x, use ys] in ys
         [ys-rec (lambda (x)
                   (rec-in (list (bind (lt "ys" 3) (cons-of x (lt "ys" 3))))
                           (use (lt "ys" 3))))])
    ;; A group in a thunk def: its own letrec in the thunk.
    (check-top! letrec-tops m 16 "nest"
                (fun (list x0)
                     (rec-in (list (bind (lt "a" 4) (con-ir ihash (lit 1)))
                                   (bind (lt "xs" 1)
                                         (con-ir cons-con (u (lt "a" 4)) (u (lx "t" 2))))
                                   (bind (lx "t" 2) (thunk (ys-rec x0))))
                             (use (lt "xs" 1)))))
    ;; A group in a lambda in a value def.
    (check-top! letrec-tops m 17 "nestf"
                (fun (list x0)
                     (rec-in (list (bind (lt "a" 4)
                                         (fun (list (lx "z" 2)) (ys-rec (lx "z" 2))))
                                   (bind (lt "fs" 1) (cons-of (lt "a" 4) (lt "fs" 1))))
                             (use (lt "fs" 1)))))
    ;; An inner value with an outer value in a strict field: fine, the
    ;; outer group is built before the thunk runs.
    (check-top! letrec-tops m 18 "nestw"
                (fun (list x0)
                     (rec-in (list (bind (lt "ws" 1)
                                         (con-ir cons-con (u (lx "t" 2)) (u (lt "ws" 1))))
                                   (bind (lx "t" 2)
                                         (thunk
                                          (rec-in (list (bind (lt "u" 3)
                                                              (con-ir w-con
                                                                      (u (lt "ws" 1)))))
                                                  (use (lt "u" 3))))))
                             (use (lt "ws" 1)))))
    ;; A tuple var arg fits in the mode: a value.
    (check-top! letrec-tops m 19 "tupv"
                (fun (list (ix "p" 2) (lx "p" 3))
                     (rec-in (list (bind (lt "r" 1)
                                         (con-ir r-con (u (ix "p" 2)) (u (lx "p" 3))
                                                 (u (lt "r" 1)))))
                             (use (lt "r" 1)))))
    ;; A tuple worker arg does not: a thunk.
    (check-top! letrec-tops m 20 "tupa"
                (fun (list y0)
                     (rec-in (list (bind (lx "r" 1)
                                         (thunk
                                          (let-in (lt "r" 2)
                                                  (con-ir r-con (u y0) (u (lx "r" 1))
                                                          (u (lx "r" 1)))
                                                  (use (lt "r" 2))))))
                             (tail-force (lx "r" 1) (lt "y" 3)))))
    ;; The same for a sum var and a sum worker.
    (check-top! letrec-tops m 21 "sumv"
                (fun (list (w "s" 2) (lx "s" 3))
                     (rec-in (list (bind (lt "q" 1)
                                         (con-ir q-con (u (w "s" 2)) (u (lx "s" 3))
                                                 (u (lt "q" 1)))))
                             (use (lt "q" 1)))))
    (check-top! letrec-tops m 22 "suma"
                (fun (list x0)
                     (rec-in (list (bind (lx "q" 1)
                                         (thunk
                                          (let-in (lt "r" 2)
                                                  (con-ir q-con (list 'lit '(num word 1))
                                                          (u x0) (u (lx "q" 1)))
                                                  (use (lt "r" 2))))))
                             (tail-force (lx "q" 1) (lt "y" 3)))))
    ;; A pap value with a thunk float, and a con whose float applies it.
    (check-top! letrec-tops m 23 "papv"
                (fun (list x0)
                     (rec-in (list (bind (lx "a" 3) (thunk (call g2 (u x0) (u x0))))
                                   (bind (lt "p" 1) (pap-ir g2 (u (lx "a" 3))))
                                   (bind (lx "a" 4) (thunk (apply-ir (lt "p" 1) (u x0))))
                                   (bind (lt "xs" 2) (cons-of (lx "a" 4) (lt "xs" 2))))
                             (use (lt "p" 1)))))
    ;; A pap of a group fun: the fun escapes (known_calls #f).
    (check-top! letrec-tops m 24 "papg"
                (fun (list x0)
                     (rec-in (list (bind (lt "p" 1) (pap-ir (lt "h" 2) (u x0)))
                                   (bind (lt "h" 2)
                                         (fun (list (lx "a" 3) (lx "b" 4))
                                              (apply-ir (lt "p" 1) (u (lx "b" 4))))))
                             (use (lt "p" 1)))))
    ;; Strict fields hold earlier floats, innermost first.
    (check-top! letrec-tops m 25 "sfl"
                (fun (list x0)
                     (rec-in (list (bind (lt "a" 2) (con-ir nil-con))
                                   (bind (lt "a" 3) (con-ir w-con (u (lt "a" 2))))
                                   (bind (lt "a" 4) (cons-of (lt "a" 3) (lt "ws" 1)))
                                   (bind (lt "a" 5) (con-ir w-con (u (lt "a" 4))))
                                   (bind (lt "ws" 1) (cons-of (lt "a" 5) (lt "ws" 1))))
                             (use (lt "ws" 1)))))
    ;; A strict field may hold a later group fun.
    (check-top! letrec-tops m 26 "sfun2"
                (fun (list x0)
                     (rec-in (list (bind (lt "vv" 1)
                                         (con-ir v-con (u (lt "f" 2)) (u (lt "vv" 1))))
                                   (bind (lt "f" 2)
                                         (fun (list (lx "z" 3))
                                              (call (lt "f" 2) (u (lx "z" 3))))))
                             (use (lt "vv" 1)))))))

;; The lazy-floats mode: off in a new env and after begin-entry!; on
;; and off give back the old mode. rec-value? only in the mode.
(let* ([env (lower-env-with-stubs exprs)]
       [x (ir:make-var (core:make-l "x" 0) core:lifted #t)]
       [y (ir:make-var (core:make-l "y" 1) core:lifted #t)]
       [g (ir:make-var (e-name "Exprs" "g") core:lifted #t)])
  (check-equal! "lazy floats: off at first" #f (lazy-floats? env))
  (check-equal! "lazy floats: no rec value when off" #f (rec-value? env x))
  (let ([old (lazy-floats-on! env (list x))])
    (check-equal! "lazy floats: on" #t (lazy-floats? env))
    (check-equal! "lazy floats: a rec value" #t (rec-value? env x))
    (check-equal! "lazy floats: not a rec value" #f (rec-value? env y))
    (check-equal! "lazy floats: a top is no rec value" #f (rec-value? env g))
    (let ([on (lazy-floats-off! env)])
      (check-equal! "lazy floats: off" #f (lazy-floats? env))
      (restore-lazy-floats! env on)
      (check-equal! "lazy floats: restored" #t (rec-value? env x)))
    (begin-entry! env (car (cf:vcore-binds exprs)))
    (check-equal! "lazy floats: off after begin-entry!" #f (lazy-floats? env))
    (restore-lazy-floats! env old)
    (check-equal! "lazy floats: the old mode back" #f (lazy-floats? env))))

(define case-tops (lowered "tests/lower/case.vcore"))
(let* ([m "Case"]
       [x0 (lx "x" 0)]
       [t0 (lx "t" 0)]
       [w1 (lt "w" 1)]
       [acon (lambda (occ) (list 'acon (list 'e "main" m occ)))]
       [case-of (lambda (a alts) (list 'case a alts))]
       [alt (lambda (c bs rhs) (list 'alt c bs rhs))]
       [dflt (lambda (rhs) (list 'alt 'default '() rhs))]
       ;; eval w1 = t0 in case w1 of alts
       [case-t (lambda (alts) (eval-in w1 (use t0) (case-of (u w1) alts)))]
       [ihash '(e "ghc-internal" "GHC.Internal.Types" "I#")])
  (check-top! case-tops m 2 "fields"
              (fun (list t0 (lx "x" 1))
                   (eval-in (lt "w" 2) (use t0)
                            (case-of (u (lt "w" 2))
                                     (list (dflt (tail-force (lx "x" 1) (lt "y" 6)))
                                           (alt (acon "B") (list (lx "y" 3))
                                                (tail-force (lx "y" 3) (lt "y" 7)))
                                           (alt (acon "P") (list (lt "s" 4) (lx "l" 5))
                                                (use (lt "s" 4))))))))
  (check-top! case-tops m 3 "lits"
              (fun (list (ix "n" 0))
                   (case-of (u (ix "n" 0))
                            (list (dflt '(atom (lit (num int 0))))
                                  (alt '(alit (num int 1)) '() (list 'atom one-lit))))))
  (check-top! case-tops m 4 "bndr" (fun (list t0) (case-t (list (dflt (use w1))))))
  ;; w is evaluated, so the inner case binder v is an alias of w.
  (check-top! case-tops m 5 "nested"
              (fun (list t0)
                   (case-t (list (dflt (case-of (u w1)
                                                (list (dflt (use w1))
                                                      (alt (acon "B") (list (lx "y" 3))
                                                           (use w1)))))))))
  (check-top! case-tops m 6 "scrutApp"
              (fun (list x0)
                   (eval-in w1 (call (top m "two" #t) (u x0) (u x0))
                            (case-of (u w1) (list (dflt (use w1)))))))
  (check-top! case-tops m 7 "empty" (fun (list t0) (case-t '())))
  (check-top! case-tops m 10 "emptyApp"
              (fun (list x0)
                   (eval-in w1 (call (top m "two" #t) (u x0) (u x0))
                            (case-of (u w1) '()))))
  (check-top! case-tops m 8 "unl"
              (fun (list x0)
                   (eval-in (ix "n" 1) (call (top m "mk" #t) (u x0))
                            (case-of (u (ix "n" 1))
                                     (list (dflt (let-in (lt "r" 2)
                                                         (con-ir ihash (u (ix "n" 1)))
                                                         (use (lt "r" 2)))))))))
  ;; k's param rep comes from the kind of the existential a.
  (let* ([g-x (eval-in (lt "h" 7) (use (lx "g" 4)) (apply-ir (lt "h" 7) (u (lx "x" 3))))]
         [rhs (eval-in (lt "h" 6) (use (lx "k" 5))
                       (let-in (lx "a" 8) (thunk g-x)
                               (apply-ir (lt "h" 6) (u (lx "a" 8)))))])
    (check-top! case-tops m 9 "exist"
                (fun (list (lx "e" 0))
                     (eval-in w1 (use (lx "e" 0))
                              (case-of (u w1)
                                       (list (alt (acon "MkE")
                                                  (list (lx "x" 3) (lx "g" 4) (lx "k" 5))
                                                  rhs)))))))
  (check-equal! "Case: eleven tops" 11 (length case-tops)))

;;; Boxes, List, GADTs (T02a)

(define box-tops (lowered "tests/lower/box.vcore"))
(let* ([m "Box"]
       [x0 (lx "x" 0)]
       [b1 (lt "b" 1)]
       [acon (lambda (occ) (list 'acon (list 'e "main" m occ)))]
       [alt (lambda (c bs rhs) (list 'alt c bs rhs))]
       ;; eval b1 = x0 in body
       [eval-b (lambda (body) (eval-in b1 (use x0) body))]
       ;; eval n = b1 in n: a box field, no case node
       [field (lambda (n) (eval-in n (use b1) (use n)))])
  (check-top! box-tops m 0 "unI" (fun (list x0) (eval-b (field (ix "n" 2)))))
  ;; b1 is evaluated, so the inner case binder c is an alias of it.
  (check-top! box-tops m 1 "again"
              (fun (list x0) (eval-b (eval-in (ix "n" 2) (use b1) (field (ix "m" 4))))))
  ;; The default beside a box acon goes.
  (check-top! box-tops m 2 "dflt"
              (fun (list x0) (eval-b (field (ix "n" 2)))))
  ;; No box: onlyDflt (a default only), rec (a lifted field), twoI (two
  ;; cons) and zcase (a zero field: a tag) are generic.
  (check-top! box-tops m 3 "onlyDflt"
              (fun (list x0)
                   (eval-b (list 'case (u b1) (list (alt 'default '() (use b1)))))))
  (check-top! box-tops m 4 "own" (fun (list x0) (eval-b (field (ix "n" 2)))))
  (check-top! box-tops m 5 "unlBox"
              (fun (list x0) (eval-b (field (var-l "a" 2 'unlifted #t)))))
  (check-top! box-tops m 6 "exBox" (fun (list x0) (eval-b (field (ix "n" 3)))))
  (check-top! box-tops m 7 "rec"
              (fun (list x0)
                   (eval-b (list 'case (u b1)
                                 (list (alt (acon "R") (list (lx "y" 2))
                                            (tail-force (lx "y" 2) (lt "y" 3))))))))
  (check-top! box-tops m 8 "twoI"
              (fun (list x0)
                   (eval-b (list 'case (u b1)
                                 (list (alt (acon "TA") (list (ix "n" 2))
                                            (use (ix "n" 2)))
                                       (alt (acon "TB") (list (ix "m" 3))
                                            (use (ix "m" 3))))))))
  (check-top! box-tops m 9 "zcase"
              (fun (list (lx "x" 2))
                   (eval-in (lt "b" 3) (use (lx "x" 2))
                            (list 'case (u (lt "b" 3))
                                  (list (alt (acon "Z") (list (var-l "co" 4 'zero #t))
                                             '(atom (lit (num int 0)))))))))
  (check-equal! "Box: ten tops" 10 (length box-tops)))

;; con-box?: one con, one REPARG of a scalar rep that is not lifted.
(let ([benv (lower-env-with-stubs (read-clean "tests/lower/box.vcore"))])
  (check-equal! "con-box?"
                '(#t #t #t #t #f #f #f)
                (map (lambda (n)
                       (let ([cr (lookup-con benv n)])
                         (and cr (con-box? cr))))
                     (list (ghc "GHC.Internal.Types" "I#") (e-name "Box" "B")
                           (e-name "Box" "BA") (e-name "Box" "BE") (e-name "Box" "R")
                           (e-name "Box" "TA") (e-name "Box" "Z")))))

;; List keeps Core's con names; codegen reads pair or nil from the repr.
(define list-tops (lowered "tests/lower/list.vcore"))
(let* ([m "List"]
       [lcon (lambda (occ) (list 'e "ghc-internal" "GHC.Internal.Types" occ))]
       [acon (lambda (occ) (list 'acon (lcon occ)))]
       [alt (lambda (c bs rhs) (list 'alt c bs rhs))]
       [xs0 (lx "xs" 0)])
  (check-top! list-tops m 0 "hd"
              (fun (list xs0 (lx "d" 1))
                   (eval-in (lt "b" 2) (use xs0)
                            (list 'case (u (lt "b" 2))
                                  (list (alt (acon "[]") '()
                                             (tail-force (lx "d" 1) (lt "y" 5)))
                                        (alt (acon ":") (list (lx "y" 3) (lx "ys" 4))
                                             (tail-force (lx "y" 3) (lt "y" 6))))))))
  (check-top! list-tops m 1 "tl"
              (fun (list xs0)
                   (eval-in (lt "b" 1) (use xs0)
                            (list 'case (u (lt "b" 1))
                                  (list (alt 'default '() (use (lt "b" 1)))
                                        (alt (acon ":") (list (lx "y" 2) (lx "ys" 3))
                                             (tail-force (lx "ys" 3) (lt "y" 4))))))))
  (check-top! list-tops m 2 "push"
              (fun (list (lx "x" 0) (lx "xs" 1))
                   (let-in (lt "r" 2) (con-ir (lcon ":") (u (lx "x" 0)) (u (lx "xs" 1)))
                           (use (lt "r" 2)))))
  (check-top! list-tops m 3 "single"
              (fun (list (lx "x" 0))
                   (let-in (lt "a" 1) (con-ir (lcon "[]"))
                           (let-in (lt "r" 2)
                                   (con-ir (lcon ":") (u (lx "x" 0)) (u (lt "a" 1)))
                                   (use (lt "r" 2))))))
  (check-equal! "List: nil" (list 'top (top m "nil" #t) (con-ir (lcon "[]")))
                (list-ref list-tops 4))
  (check-equal! "List: five tops" 5 (length list-tops)))

;; A GADT equality is a zero-width field; a cobndr among the
;; existentials is no binder, and its coarg fills no field.
(define gadt-tops (lowered "tests/lower/gadt.vcore"))
(let* ([m "Gadt"]
       [acon (lambda (occ) (list 'acon (list 'e "main" m occ)))]
       [alt (lambda (c bs rhs) (list 'alt c bs rhs))])
  (check-top! gadt-tops m 0 "gi"
              (fun (list (lx "g" 2) (lx "d" 3))
                   (eval-in (lt "w" 4) (use (lx "g" 2))
                            (list 'case (u (lt "w" 4))
                                  (list (alt (acon "GI")
                                             (list (var-l "co" 5 'zero #t) (lx "n" 6))
                                             (tail-force (lx "n" 6) (lt "y" 8)))
                                        (alt (acon "GA") (list (lx "y" 7))
                                             (tail-force (lx "d" 3) (lt "y" 9))))))))
  (check-top! gadt-tops m 1 "mkX"
              (fun (list (lx "x" 0))
                   (eval-in (lt "w" 1) (use (lx "x" 0))
                            (list 'case (u (lt "w" 1))
                                  (list (alt (acon "MkX") (list (lx "n" 3))
                                             (tail-force (lx "n" 3) (lt "y" 4))))))))
  ;; The coarg that fills c is skipped: MkX has one field.
  (check-top! gadt-tops m 2 "buildX"
              (fun (list (lx "x" 0))
                   (let-in (lt "r" 1) (con-ir (list 'e "main" m "MkX") (u (lx "x" 0)))
                           (use (lt "r" 1)))))
  (check-equal! "Gadt: sX, a static con"
                (list 'top (top m "sX" #t)
                      (con-ir (list 'e "main" m "MkX") (u (top m "one" #t))))
                (list-ref gadt-tops 4))
  (check-equal! "Gadt: five tops" 5 (length gadt-tops)))

;;; Unary classes and newtypes

;; Note [Unary class magic]: unary workers and ops are erased, the
;; own selectors are identity funs, an erased acon case is lazy.
(define unary-tops (lowered "tests/lower/unary.vcore"))
(let* ([m "Unary"]
       [d2 (lx "d" 2)]
       [x3 (lx "x" 3)]
       [x0 (lx "x" 0)]
       [d0 (lx "d" 0)]
       [f0 (lx "f" 0)]
       [op (top m "op" #t)]
       [fuc-int (top m "$fUCInt" #f)]
       [base (lambda (occ) (list 'e "ghc-internal" "GHC.Internal.Base" occ))]
       [sel (lambda () (fun (list d2) (tail-force d2 (lt "y" 3))))]
       ;; eval h = f in apply h [a]
       [app-of (lambda (f h a) (eval-in h (use f) (list 'apply h (list a))))])
  (check-top! unary-tops m 0 "op" (sel))
  (check-top! unary-tops m 1 "$p1V" (sel))
  (check-top! unary-tops m 2 "kv" (sel))
  ;; Two is not unary: its selector is a case.
  (check-top! unary-tops m 3 "t1"
              (fun (list d2)
                   (eval-in (lt "w" 3) (use d2)
                            (list 'case (u (lt "w" 3))
                                  (list (list 'alt (list 'acon (list 'e "main" m "C:Two"))
                                              (list (lx "x" 4) (lx "y" 5))
                                              (tail-force (lx "x" 4) (lt "y" 6))))))))
  (check-equal! "Unary: $fUCInt (a thunk of $cop)"
                (list 'top fuc-int (thunk (use (top m "$cop" #t))))
                (list-ref unary-tops 5))
  (check-top! unary-tops m 7 "$fUCList"
              (fun (list d2)
                   (let-in (lt "p" 3) (pap-ir (top m "$cop2" #t) (u d2))
                           (use (lt "p" 3)))))
  ;; The inner arg's slot rep comes from op's TYPE.
  (check-top! unary-tops m 8 "g"
              (fun (list d2 x3)
                   (eval-in (lt "h" 4) (use d2)
                            (let-in (lx "a" 6) (thunk (app-of d2 (lt "h" 5) (u x3)))
                                    (apply-ir (lt "h" 4) (u (lx "a" 6)))))))
  (check-equal! "Unary: h (a CAF of $fUCInt)"
                (list 'top (top m "h" #f) (thunk (tail-force fuc-int (lt "y" 0))))
                (list-ref unary-tops 9))
  ;; $fUCInt = C:UC @Int $cop is an own alias top: op @Int $fUCInt x
  ;; calls $cop (S06.T01e).
  (check-top! unary-tops m 10 "k" (fun (list x0) (call (top m "$cop" #t) (u x0))))
  (check-top! unary-tops m 11 "al" (fun (list d2 x3) (app-of d2 (lt "h" 5) (u x3))))
  ;; A bare C:UC is the identity fun.
  (check-top! unary-tops m 12 "bareCon"
              (fun (list f0)
                   (eval-in (lt "h" 1) (use f0)
                            (let-in (lt "a" 4)
                                    (fun (list (lx "eta" 2))
                                         (tail-force (lx "eta" 2) (lt "y" 3)))
                                    (apply-ir (lt "h" 1) (u (lt "a" 4)))))))
  (check-top! unary-tops m 13 "bareOp" (fun (list f0) (app-of f0 (lt "h" 1) (u op))))
  (check-top! unary-tops m 14 "ext1" (fun (list d0) (tail-force d0 (lt "y" 1))))
  (check-top! unary-tops m 15 "ext2"
              (fun (list d0 (lx "x" 1)) (app-of d0 (lt "h" 2) (u (lx "x" 1)))))
  (check-top! unary-tops m 16 "ext3"
              (fun (list d0)
                   (app-of (list 'var (base "en1") 'lifted #f) (lt "h" 1) (u d0))))
  (check-top! unary-tops m 17 "dcall" (fun (list d2) (call (top m "$fUCList" #t) (u d2))))
  ;; Erased acon cases: w and m are aliases of d, or w is a thunk.
  (check-top! unary-tops m 18 "ec1" (fun (list d2 x3) (app-of d2 (lt "h" 6) (u x3))))
  (check-top! unary-tops m 19 "ec2"
              (fun (list (lx "xs" 0))
                   (let-in (lx "w" 1)
                           (thunk (call (top m "$fUCList" #t) (u fuc-int)))
                           (app-of (lx "w" 1) (lt "h" 3) (u (lx "xs" 0))))))
  (check-top! unary-tops m 20 "ec3" (fun (list d2 x3) (app-of d2 (lt "h" 6) (u x3))))
  ;; A default-only case is generic: it forces d.
  (check-top! unary-tops m 21 "ecD"
              (fun (list d2)
                   (eval-in (lt "w" 3) (use d2)
                            (list 'case (u (lt "w" 3))
                                  (list (list 'alt 'default '() (use (lt "w" 3))))))))
  (check-equal! "Unary: sx = C:K @T A is con A"
                (list 'top (top m "sx" #t) (con-ir (list 'e "main" m "A")))
                (list-ref unary-tops 22))
  (check-equal! "Unary: sy, sx in a strict field"
                (list 'top (top m "sy" #t)
                      (con-ir (list 'e "main" m "Q") (u (top m "sx" #t))))
                (list-ref unary-tops 23))
  ;; d is a known fun: a call, in tail, so f is a join.
  (check-top! unary-tops m 24 "kc"
              (fun (list x0)
                   (join-in (lt "f" 1) (list (lx "y" 2))
                            (tail-force (lx "y" 2) (lt "y" 3))
                            (jump (lt "f" 1) (u x0)))))
  ;; A dict that is no atom, applied to more args.
  (check-top! unary-tops m 25 "dl"
              (fun (list d0 (lx "xs" 1))
                   (eval-in (lt "h" 2) (call (top m "$fUCList" #t) (u d0))
                            (apply-ir (lt "h" 2) (u (lx "xs" 1))))))
  ;; A worker with more args, through a cast.
  (check-top! unary-tops m 26 "wc"
              (fun (list f0 (lx "x" 1)) (app-of f0 (lt "h" 2) (u (lx "x" 1)))))
  ;; Casts around the op head, around the dict; nested workers.
  (check-top! unary-tops m 27 "ch" (fun (list d0) (tail-force d0 (lt "y" 1))))
  (check-top! unary-tops m 28 "ca" (fun (list d0) (tail-force d0 (lt "y" 1))))
  (check-top! unary-tops m 29 "nv" (fun (list f0) (tail-force f0 (lt "y" 1))))
  (check-equal! "Unary: 30 tops" 30 (length unary-tops)))

;; unary-op?: own ops by their dictsel mark, imported ones by the
;; classop kind and the class's UNARY.
(let ([uenv (lower-env-with-stubs (read-clean "tests/lower/unary.vcore"))]
      [denv (lower-env-with-stubs (read-ok "tests/core/golden/main/Decls.vcore"))])
  (check-equal! "unary-op?: Unary"
                '(#t #t #t #f #f #t #f #f)
                (map (lambda (n) (unary-op? uenv n))
                     (list (e-name "Unary" "op") (e-name "Unary" "$p1V")
                           (e-name "Unary" "kv") (e-name "Unary" "t1")
                           (e-name "Unary" "g")
                           (ghc "GHC.Internal.Base" "eop") (ghc "GHC.Internal.Base" "en1")
                           (core:make-l "d" 2))))
  (check-equal! "unary-op?: Decls"
                '(#t #t #f #f #f)
                (map (lambda (occ) (unary-op? denv (e-name "Decls" occ)))
                     '("u" "$p1V" "$p1Sh" "area" "nm"))))

;; The golden Decls: u and $p1V are identity funs, $p1Sh (Sh is not
;; unary) a case on C:Sh.
(let* ([v (read-ok "tests/core/golden/main/Decls.vcore")]
       [want '("$p1V" "u" "$p1Sh")]
       [binds (filter (lambda (b)
                        (match b
                          [(core:nonrec bndr _)
                           (match (bndr-name bndr)
                             [(core:e _ _ occ)
                              (pair? (memp (lambda (w) (string=? w occ)) want))]
                             [else #f])]
                          [else #f]))
                      (cf:vcore-binds v))]
       [tops (map ir->datum
                  (ir:module-binds (lower-with-stubs (cf:vcore-with-binds v binds))))]
       [rhs-of (lambda (occ)
                 (caddr (find (lambda (t) (string=? (list-ref (cadr (cadr t)) 3) occ))
                              tops)))]
       ;; fun (d) (eval y = d in y), y the next serial after d's.
       [ident (lambda (rhs)
                (let ([p (car (cadr rhs))])
                  (fun (list p)
                       (tail-force p (var-l "y" (+ 1 (caddr (cadr p))) 'lifted #t)))))])
  (check-equal! "Decls: three selectors" 3 (length tops))
  (check-equal! "Decls: $p1V is fun (d) d" (ident (rhs-of "$p1V")) (rhs-of "$p1V"))
  (check-equal! "Decls: u is fun (d) d" (ident (rhs-of "u")) (rhs-of "u"))
  (check-equal! "Decls: $p1Sh is a case on C:Sh" 'eval (car (caddr (rhs-of "$p1Sh")))))

;;; Primops (Note [Primops])

;; Reps from types with substitution (Note [Reps from types]), on the
;; extids and extdecls of prims.vcore.
(let* ([pv (read-clean "tests/lower/prims.vcore")]
       [penv (lower-env-with-stubs pv)]
       [types (lambda (occ args) (core:make-tcon (ghc "GHC.Internal.Types" occ) args))]
       [prim-ty (lambda (occ args) (core:make-tcon (ghc "GHC.Internal.Prim" occ) args))]
       [tprom (lambda (occ args) (core:make-tprom (ghc "GHC.Internal.Types" occ) args))]
       [lifted (tprom "Lifted" '())]
       [int-hash (prim-ty "Int#" '())]
       [rw (prim-ty "RealWorld" '())]
       [opt-datum (lambda (r) (if r (ir->datum r) 'none))]
       [reps (lambda (occ tys n)
               (map opt-datum
                    (inst-reps penv (type-of penv (ghc "GHC.Internal.Prim" occ))
                               (map core:make-tyarg tys) n)))]
       [rep-of (lambda (ty) (opt-datum (type-rep penv '() ty)))])
  (check-equal! "inst-reps: raise# at Int#" '(lifted int)
                (reps "raise#" (list lifted (tprom "IntRep" '()) int-ty int-hash) 1))
  (check-equal! "inst-reps: raise# with no type args" '(none none) (reps "raise#" '() 1))
  (check-equal! "inst-reps: newMutVar# @Lifted" '(lifted zero (tuple (zero unlifted)))
                (reps "newMutVar#" (list lifted int-ty rw) 2))
  ;; Only l given: a's rep is from its kind, TYPE (BoxedRep l).
  (check-equal! "inst-reps: newMutVar# @Unlifted" '(unlifted lifted)
                (reps "newMutVar#" (list (tprom "Unlifted" '())) 1))
  (check-equal! "inst-reps: quotRemInt#" '(int int (tuple (int int)))
                (reps "quotRemInt#" '() 2))
  ;; raise# at a function type: the spine goes on in b's instance.
  (check-equal! "inst-reps: raise# over-applied" '(lifted lifted lifted)
                (reps "raise#" (list lifted (tprom "BoxedRep" (list lifted)) int-ty
                                     (core:make-arrow core:tt core:many int-ty int-ty))
                      2))
  (check-equal! "type-rep: Unit#" 'zero (rep-of (types "Unit#" '())))
  (check-equal! "type-rep: Solo# of Int#" '(tuple (int))
                (rep-of (types "Solo#" (list (tprom "IntRep" '()) int-hash))))
  (check-equal! "type-rep: Tuple2# of State# and Int" '(tuple (zero lifted))
                (rep-of (types "Tuple2#"
                               (list (tprom "TupleRep"

 (list (tprom "[]" (list (types "RuntimeRep" '())))))
                                     (tprom "BoxedRep" (list lifted))
                                     (prim-ty "State#" (list rw))
                                     int-ty))))
  ;; No capture: raise#'s own b is (l "b" 3). A type lam binder of the
  ;; code with that name, of kind TYPE IntRep, is the type arg.
  (begin-entry! penv (car (cf:vcore-binds pv)))
  (let ([b (core:make-tybndr (core:make-l "b" 3)
                             (prim-ty "TYPE" (list (tprom "IntRep" '()))))])
    (bind-tyvars! penv (list b))
    (check-equal! "inst-reps: no capture" '(lifted int)
                  (reps "raise#" (list lifted (tprom "BoxedRep" (list lifted)) int-ty
                                       (core:make-tv (core:make-l "b" 3)))
                        1))
    (unbind-tyvars! penv (list b))))

;; prims.vcore: saturated, under- and over-applied primops, State#
;; tokens, the ok-for-speculation floats, tagToEnum# and dataToTag*#.
(define prims-tops (lowered "tests/lower/prims.vcore"))
(let* ([m "Prims"]
       [prim-ir (lambda (occ as eff ool) (list 'prim (list 'primop occ) as eff ool))]
       [x0 (ix "x" 0)]
       [y1 (ix "y" 1)]
       [zv (lambda (occ n) (var-l occ n 'zero #t))]
       [i-hash '(e "ghc-internal" "GHC.Internal.Types" "I#")]
       [zero-lit (list 'atom (lit 0))]
       [g-apply (lambda (a f)
                  ;; \g -> g (fun …): eval h = g in let a = f in apply h a
                  (fun (list (lx "g" 0))
                       (eval-in (lt "h" 1) (use (lx "g" 0))
                                (let-in a f (apply-ir (lt "h" 1) (u a))))))]
       [check! (lambda (i occ rhs) (check-top! prims-tops m i occ rhs))])
  (check! 0 "plus" (fun (list x0 y1) (prim-ir "+#" (list (u x0) (u y1)) 'no_effect #f)))
  (check! 1 "two"
          (fun (list x0 y1 (ix "z" 2))
               (eval-in (ix "a" 3) (prim-ir "+#" (list (u x0) (u y1)) 'no_effect #f)
                        (eval-in (ix "a" 4)
                                 (prim-ir "-#" (list (u y1) (u (ix "z" 2))) 'no_effect #f)
                                 (prim-ir "*#" (list (u (ix "a" 3)) (u (ix "a" 4)))
                                          'no_effect #f)))))
  (check! 2 "unk"
          (fun (list (lx "f" 0) (ix "x" 1) (ix "y" 2))
               (eval-in (lt "h" 3) (use (lx "f" 0))
                        (eval-in (ix "a" 4)
                                 (prim-ir "+#" (list (u (ix "x" 1)) (u (ix "y" 2)))
                                          'no_effect #f)
                                 (apply-ir (lt "h" 3) (u (ix "a" 4)))))))
  (check! 3 "scrut"
          (fun (list x0 y1)
               (eval-in (ix "w" 2) (prim-ir "==#" (list (u x0) (u y1)) 'no_effect #f)
                        (list 'case (u (ix "w" 2))
                              (list (list 'alt 'default '() (use y1))
                                    (list 'alt (list 'alit '(num int 1)) '()
                                          (use x0)))))))
  (check! 4 "bare"
          (g-apply (lt "a" 3)
                   (fun (list (ix "eta" 2))
                        (prim-ir "negateInt#" (list (u (ix "eta" 2))) 'no_effect #f))))
  (check! 5 "mask"
          (fun (list (lx "act" 0))
               (let-in (lt "f" 2)
                       (fun (list (zv "eta" 1))
                            (prim-ir "maskAsyncExceptions#"
                                     (list (u (lx "act" 0)) (u (zv "eta" 1)))
                                     'read_write_effect #t))
                       (use (lt "f" 2)))))
  (check! 6 "over"
          (fun (list (lx "e" 0) (lx "x" 1))
               (eval-in (lt "r" 2)
                        (prim-ir "raise#" (list (u (lx "e" 0))) 'throws_exception #t)
                        (apply-ir (lt "r" 2) (u (lx "x" 1))))))
  (check! 7 "newmv"
          (fun (list (lx "f" 0) (lx "x" 1) (zv "s" 2))
               (let-in (lx "a" 4)
                       (thunk (eval-in (lt "h" 3) (use (lx "f" 0))
                                       (apply-ir (lt "h" 3) (u (lx "x" 1)))))
                       (prim-ir "newMutVar#" (list (u (lx "a" 4)) (u (zv "s" 2)))
                                'read_write_effect #t))))
  (check! 8 "wmv"
          (fun (list (var-l "mv" 0 'unlifted #t) (lx "x" 1) (zv "s" 2))
               (eval-in (zv "s2" 3)
                        (prim-ir "writeMutVar#"
                                 (list (u (var-l "mv" 0 'unlifted #t)) (u (lx "x" 1))
                                       (u (zv "s" 2)))
                                 'read_write_effect #f)
                        (list 'case (u (zv "s2" 3))
                              (list (list 'alt 'default '() (use (zv "s2" 3))))))))
  ;; let x = I# (y +# 1#) in x: the eval floats out, x is a con.
  (check! 9 "fl1"
          (fun (list (ix "y" 0))
               (eval-in (ix "a" 2)
                        (prim-ir "+#" (list (u (ix "y" 0)) (lit 1)) 'no_effect #f)
                        (let-in (lt "x" 1) (con-ir i-hash (u (ix "a" 2)))
                                (use (lt "x" 1))))))
  ;; quotInt# y z and quotInt# y 0# can fail: no float, the eval
  ;; stays in the rhs (a thunk, then a nullary join: x is only
  ;; returned).
  (check! 10 "fl2"
          (fun (list (ix "y" 0) (ix "z" 1))
               (join-in (lx "x" 2) '()
                        (eval-in (ix "a" 3)
                                 (prim-ir "quotInt#" (list (u (ix "y" 0)) (u (ix "z" 1)))
                                          'can_fail #f)
                                 (let-in (lt "r" 4) (con-ir i-hash (u (ix "a" 3)))
                                         (use (lt "r" 4))))
                        (jump (lx "x" 2)))))
  (check! 11 "fl3"
          (fun (list (ix "y" 0))
               (join-in (lx "x" 1) '()
                        (eval-in (ix "a" 2)
                                 (prim-ir "quotInt#" (list (u (ix "y" 0)) (lit 0))
                                          'can_fail #f)
                                 (let-in (lt "r" 3) (con-ir i-hash (u (ix "a" 2)))
                                         (use (lt "r" 3))))
                        (jump (lx "x" 1)))))
  ;; quotInt# y 3#: GHC's div rule, a value.
  (check! 12 "fl4"
          (fun (list (ix "y" 0))
               (eval-in (ix "a" 2)
                        (prim-ir "quotInt#" (list (u (ix "y" 0)) (lit 3)) 'can_fail #f)
                        (let-in (lt "x" 1) (con-ir i-hash (u (ix "a" 2)))
                                (use (lt "x" 1))))))
  (let ([neg (fun (list (ix "eta" 0))
                  (prim-ir "negateInt#" (list (u (ix "eta" 0))) 'no_effect #f))])
    (check-equal! "Prims: kneg = K negateInt# is a thunk"
                  (list 'top (top m "kneg" #f)
                        (thunk (let-in (lt "a" 1) neg
                                       (let-in (lt "r" 2) (con-ir '(e "main" "Prims" "K")
                                                                  (u (lt "a" 1)))
                                               (use (lt "r" 2))))))
                  (list-ref prims-tops 13))
    (check-equal! "Prims: fneg = negateInt# is a CAF"
                  (list 'top (top m "fneg" #f)
                        (thunk (let-in (lt "f" 1) neg (use (lt "f" 1)))))
                  (list-ref prims-tops 14)))
  (check! 15 "tte"
          (fun (list x0 y1)
               (eval-in (ix "a" 2) (prim-ir "==#" (list (u x0) (u y1)) 'no_effect #f)
                        (eval-in (lt "r" 3) (use (ix "a" 2)) (use (lt "r" 3))))))
  (check! 16 "ttp"
          (g-apply (lt "a" 4)
                   (fun (list (ix "eta" 2))
                        (eval-in (lt "r" 3) (use (ix "eta" 2)) (use (lt "r" 3))))))
  (let ([box (fun (list (lx "x" 0)) (eval-in (lt "y" 1) (use (lx "x" 0)) zero-lit))]
        [dtt (lambda (occ)
               (fun (list (lx "x" 0))
                    (prim-ir occ (list (u (lx "x" 0))) 'throws_exception #f)))])
    (check! 17 "dti" box)
    (check! 18 "dtd" box)
    (check! 19 "dtb" (dtt "dataToTagSmall#"))
    (check! 20 "dt3" (dtt "dataToTagSmall#"))
    (check! 21 "dtl" (dtt "dataToTagLarge#")))
  (check! 22 "dtp"
          (g-apply (lt "a" 4)
                   (fun (list (lx "eta" 2))
                        (eval-in (lt "y" 3) (use (lx "eta" 2)) zero-lit))))
  (check! 23 "dte"
          (fun (list (lx "x" 0))
               (eval-in (lt "w" 1) (use (lx "x" 0))
                        (list 'case (u (lt "w" 1))
                              (list (list 'alt 'default '() zero-lit))))))
  ;; At a type var: the prim (Note [Primops]).
  (let ([expect-prim (lambda (occ)
                       (fun (list (lx "x" 2))
                            (prim-ir occ (list (u (lx "x" 2))) 'throws_exception #f)))])
    (check! 24 "dtv" (expect-prim "dataToTagSmall#"))
    (check! 25 "dtw" (expect-prim "dataToTagLarge#")))
  (check-equal! "Prims: 26 tops" 26 (length prims-tops)))

;; Errors of the primop builders, on prims.vcore with one more top.
(let* ([pv (read-clean "tests/lower/prims.vcore")]
       [prim-var (lambda (occ) (ghc-var "GHC.Internal.Prim" occ))]
       [int-hash (core:make-tcon (ghc "GHC.Internal.Prim" "Int#") '())]
       [msg (lambda (v body)
              (lower-message (cf:vcore-with-binds v (list (lam-top body core:int)))))])
  (check-equal! "tagToEnum# at Maybe Int" "tagToEnum# at a type that is no enumeration"
                (msg pv (core:make-app
                         (prim-var "tagToEnum#")
                         (list (core:make-tyarg
                                (core:make-tcon (ghc "GHC.Internal.Maybe" "Maybe")
                                                (list int-ty)))
                               x-var))))
  ;; tagToEnum# @a x, a is a type var: no tycon (GHC rejects it too).
  (check-equal! "tagToEnum# at a type var" "type arg with no tycon head"
                (msg pv (core:make-app
                         (prim-var "tagToEnum#")
                         (list (core:make-tyarg (core:make-tv (core:make-l "a" 9)))
                               x-var))))
  ;; A SIMD primop has no table entry (D162).
  (let* ([name (ghc "GHC.Internal.Prim" "plusInt8X16#")]
         [x (core:make-extid name (core:make-arrow core:tt core:many int-hash int-hash)
                             core:lifted core:primop)]
         [v (cf:vcore-with-extids pv (cons x (cf:vcore-extids pv)))])
    (check-equal! "vector primop" "unsupported in M2: vector primop plusInt8X16#"
                  (msg v (core:make-app (core:make-var name) (list x-var)))))
  ;; The table says negateInt# takes an int: a TYPE of Double# is drift.
  (let* ([name (ghc "GHC.Internal.Prim" "negateInt#")]
         [dbl (core:make-tcon (ghc "GHC.Internal.Prim" "Double#") '())]
         [x (core:make-extid name (core:make-arrow core:tt core:many dbl dbl)
                             core:lifted core:primop)]
         [v (cf:vcore-with-extids exprs (cons x (cf:vcore-extids exprs)))])
    (check-equal! "the table and the TYPE disagree" "the table and the TYPE disagree"
                  (lower-message
                   (cf:vcore-with-binds
                    v (list (lam-top (core:make-app (core:make-var name) (list x-var))
                                     core:double)))))))

;; A higher-kinded param at an unsaturated tycon, and the order of an
;; over-applied primop, on prims.vcore.
(let* ([pv (read-clean "tests/lower/prims.vcore")]
       [tprom (lambda (occ args) (core:make-tprom (ghc "GHC.Internal.Types" occ) args))]
       [lifted (tprom "Lifted" '())]
       [type-l (core:make-tcon (ghc "GHC.Internal.Prim" "TYPE")
                               (list (tprom "BoxedRep" (list lifted))))]
       [arrow (lambda (a b) (core:make-arrow core:tt core:many a b))]
       [tv (lambda (occ n) (core:make-tv (core:make-l occ n)))]
       [tyb (lambda (occ n kind) (core:make-tybndr (core:make-l occ n) kind))]
       [int-hash (core:make-tcon (ghc "GHC.Internal.Prim" "Int#") '())]
       ;; fm :: forall (f :: Type -> Type) a b. (a -> b) -> f a -> f b
       [fm (ghc "GHC.Internal.Base" "fm")]
       [fm-ty (core:make-forall
               (tyb "f" 0 (arrow type-l type-l)) core:specified
               (core:make-forall
                (tyb "a" 1 type-l) core:specified
                (core:make-forall
                 (tyb "b" 2 type-l) core:specified
                 (arrow (arrow (tv "a" 1) (tv "b" 2))
                        (arrow (core:make-tapp (tv "f" 0) (tv "a" 1))
                               (core:make-tapp (tv "f" 0) (tv "b" 2)))))))]
       [v (cf:vcore-with-extids
           pv (cons (core:make-extid fm fm-ty core:lifted core:vanilla)
                    (cf:vcore-extids pv)))]
       [fenv (lower-env-with-stubs v)]
       [at (lambda (tc)
             (map (lambda (r) (if r (ir->datum r) 'none))
                  (inst-reps fenv fm-ty
                             (map core:make-tyarg
                                  (list (core:make-tcon tc '()) int-ty int-ty))
                             2)))]
       [g (core:make-id (core:make-l "g" 0) (arrow int-ty int-ty) core:lifted #f)]
       [y (core:make-id (core:make-l "y" 1) int-hash core:int #f)]
       [top2 (lambda (body)
               (core:make-nonrec (core:make-id (e-name "Prims" "t") int-ty core:lifted #f)
                                 (core:make-lam (list g y) body)))]
       [i-hash (ghc "GHC.Internal.Types" "I#")]
       [maybe-ty (core:make-tcon (ghc "GHC.Internal.Maybe" "Maybe") '())]
       [lrep (tprom "BoxedRep" (list lifted))]
       [zero (core:make-lit (core:make-num core:int 0))])
  (check-equal! "inst-reps: f a at Maybe" '(lifted lifted lifted)
                (at (ghc "GHC.Internal.Maybe" "Maybe")))
  (check-equal! "inst-reps: f a at List" '(lifted lifted lifted)
                (at (ghc "GHC.Internal.Types" "List")))
  ;; fm @Maybe @Int @Int g (let w = I# y in w): the let arg's slot is
  ;; lifted, from f a.
  (check-equal! "fm @Maybe with a let arg" "no error"
                (lower-message
                 (cf:vcore-with-binds
                  v (list (top2 (core:make-app
                                 (core:make-var fm)
                                 (list (core:make-tyarg maybe-ty)
                                       (core:make-tyarg int-ty) (core:make-tyarg int-ty)
                                       (core:make-var (core:make-l "g" 0))
                                       (core:make-let
                                        (core:make-nonrec
                                         (int-id (core:make-l "w" 2))
                                         (core:make-app (core:make-var i-hash)
                                                        (list (core:make-var
                                                               (core:make-l "y" 1)))))
                                        (core:make-var (core:make-l "w" 2))))))))))
  ;; raise# … @(Int# -> Int) g (quotInt# y 0#): the extra arg is bound
  ;; first, so it raises divZero, as GHC.
  (check-equal! "raise# over-applied: args first"
                (list (list 'top (top "Prims" "t" #t)
                            (fun (list (lx "g" 0) (ix "y" 1))
                                 (eval-in (ix "a" 2)
                                          (list 'prim '(primop "quotInt#")
                                                (list (u (ix "y" 1)) '(lit (num int 0)))
                                                'can_fail #f)
                                          (eval-in (lt "r" 3)
                                                   (list 'prim '(primop "raise#")
                                                         (list (u (lx "g" 0)))
                                                         'throws_exception #t)
                                                   (apply-ir (lt "r" 3)
                                                             (u (ix "a" 2))))))))
                (map ir->datum
                     (ir:module-binds
                      (lower-with-stubs
                       (cf:vcore-with-binds
                        pv (list (top2 (core:make-app
                                        (ghc-var "GHC.Internal.Prim" "raise#")
                                        (list (core:make-tyarg lifted)
                                              (core:make-tyarg lrep)
                                              (core:make-tyarg int-ty)
                                              (core:make-tyarg (arrow int-hash int-ty))
                                              (core:make-var (core:make-l "g" 0))
                                              (core:make-app
                                               (ghc-var "GHC.Internal.Prim" "quotInt#")
                                               (list (core:make-var (core:make-l "y" 1))
                                                     zero))))))))))))

;; The kind of each binder of v's Core-only iface, as (occ . kind):
;; (fun N), (con C), (pap N), caf, unlifted. C is the con's name as a
;; datum.
(define (iface-kinds v)
  (map (lambda (b)
         (cons (iface:binder-occ b)
               (let ([k (iface:binder-kind b)])
                 (cond
                   [(iface:fun? k) (list 'fun (iface:fun-arity k))]
                   [(iface:static_con? k)
                    (list 'con (ir->datum (iface:static_con-con k)))]
                   [(iface:static_pap? k) (list 'pap (iface:static_pap-arity k))]
                   [(iface:caf? k) 'caf]
                   [(iface:unlifted? k) 'unlifted]
                   [else 'other]))))
       (iface:iface-binders (vcore->iface v 0 0))))

;; The occ of the IR top d (a datum).
(define (top-occ d) (list-ref (cadr (cadr d)) 3))

;; The kind of the IR top d (a datum), as iface-kinds says it. tops:
;; all the tops of d's module, as datums. A pap's N is the IR params of
;; its fun less its atoms (both flattened).
(define (ir-top-kind d tops)
  (let ([rhs (caddr d)])
    (case (car rhs)
      [(fun) (list 'fun (length (cadr rhs)))]
      [(con) (list 'con (cadr rhs))]
      [(pap)
       (let* ([f (list-ref (cadr (cadr rhs)) 3)]
              [ft (find (lambda (t) (string=? (top-occ t) f)) tops)])
         (list 'pap (- (length (cadr (caddr ft))) (length (caddr rhs)))))]
      [(string) 'unlifted]
      [else 'caf])))

;; The binder, tycon and static lines of the iface x, as print-iface
;; writes them. Its refs are left out: the Core-only iface has none.
(define (iface-entries x)
  (filter (lambda (l)
            (or (starts-with? l "(binder ") (starts-with? l "(tycon ")
                (starts-with? l "(static ")))
          (split-lines (call-with-string-output-port
                        (lambda (out) (print-iface out x))))))

;; The iface from the IR m and the Core-only iface of v (m's vcore)
;; agree: the same binders (kind, rep, exported), the same tycons
;; (D216, Note [Top kinds] in (vhc backend rep)) and the same static
;; entries.
(define (ifaces-agree! what v m)
  (check-equal! (string-append what ": the IR iface is the Core-only one")
                (iface-entries (vcore->iface v 0 0))
                (iface-entries (ir->iface m 0 0))))

;; The same for the fixture at path, which must lower whole.
(define (agree! path)
  (let ([v (read-clean path)])
    (ifaces-agree! path v (lower-with-stubs v))))
(for-each agree! '("tests/lower/bindings.vcore" "tests/lower/box.vcore"
                   "tests/lower/list.vcore" "tests/lower/gadt.vcore"
                   "tests/lower/unary.vcore" "tests/lower/prims.vcore"
                   "tests/lower/magic.vcore" "tests/lower/tuples.vcore"
                   "tests/lower/sums.vcore" "tests/lower/joins.vcore"
                   "tests/lower/letrec.vcore"))

;; heads.vcore: an arg whose head is no var, in an unknown slot (the
;; outer head is a case): its rep from its own type (expr-rep, D255).
;; Each failed with "arg of unknown rep" before M3/S07.T02.
(let* ([tops (lowered "tests/lower/heads.vcore")]
       [m "Heads"]
       [hd (lambda (occ) (top m occ #t))]
       [b0 (lx "b" 0)]
       [x1 (lx "x" 1)]
       ;; eval bb = b in case bb of DEFAULT -> rhs
       [pick (lambda (b bb rhs)
               (eval-in (lt "bb" bb) (use b)
                        (list 'case (u (lt "bb" bb))
                              (list (list 'alt 'default '() rhs)))))]
       ;; eval h = head in apply h args
       [app-h (lambda (h head . as) (eval-in h head (list 'apply h as)))]
       ;; \b x -> eval h = (case b of _ -> sink) in body
       [outer (lambda (sink h body)
                (fun (list b0 x1) (eval-in (lt "h" h) (pick b0 2 (use (hd sink))) body)))]
       ;; eval a = rhs in apply h a, a an Int#
       [unl-in (lambda (h a rhs)
                 (eval-in (ix "a" a) rhs (apply-ir (lt "h" h) (u (ix "a" a)))))]
       ;; let a = thunk rhs in apply h a
       [lazy-in (lambda (h a rhs)
                  (let-in (lx "a" a) (thunk rhs) (apply-ir (lt "h" h) (u (lx "a" a)))))])
  (check-top! tops m 8 "caseCase"
              (outer "sinkL" 4
                     (lazy-in 4 6
                              (app-h (lt "h" 5) (pick b0 3 (use (hd "inc"))) (u x1)))))
  (check-top! tops m 9 "caseUnl"
              (outer "sinkU" 4
                     (unl-in 4 6
                             (app-h (lt "h" 5) (pick b0 3 (use (hd "unbox"))) (u x1)))))
  (check-top! tops m 10 "caseTup"
              (outer "sinkT" 4
                     (list 'let-values (list (ix "a" 6) (ix "a" 7))
                           (app-h (lt "h" 5) (pick b0 3 (use (hd "pair2"))) (u x1))
                           (apply-ir (lt "h" 4) (u (ix "a" 6)) (u (ix "a" 7))))))
  (let* ([b2 (lx "b" 2)]
         [x3 (lx "x" 3)]
         [g4 (lx "g" 4)]
         [arg (app-h (lt "h" 11) (pick b2 8 (tail-force g4 (lt "y" 10))) (u x3))])
    (check-top! tops m 11 "caseForall"
                (fun (list b2 x3 g4)
                     (eval-in (lt "h" 9) (pick b2 7 (use (hd "sinkU")))
                              (unl-in 9 12 arg)))))
  (check-top! tops m 12 "letHead"
              (outer "sinkU" 4 (unl-in 4 6 (app-h (lt "h" 5) (use (hd "unbox")) (u x1)))))
  (check-top! tops m 13 "letArg"
              (outer "sinkL" 4
                     (lazy-in 4 5 (let-in (lx "y" 3) (thunk (call (hd "inc") (u x1)))
                                          (call (hd "inc") (u (lx "y" 3)))))))
  (let ([nu (pick b0 3 (tail-force (top m "nUnbox" #f) (lt "y" 5)))])
    (check-top! tops m 14 "castCase"
                (outer "sinkU" 4 (unl-in 4 7 (app-h (lt "h" 6) nu (u x1))))))
  (let ([n2 (lx "n" 2)])
    (check-top! tops m 15 "castVar"
                (fun (list b0 x1 n2)
                     (eval-in (lt "h" 4) (pick b0 3 (use (hd "sinkU")))
                              (unl-in 4 6 (app-h (lt "h" 5) (use n2) (u x1)))))))
  (let* ([y3 (lx "y" 3)]
         [body (eval-in (lt "yb" 4) (use y3)
                        (eval-in (ix "n" 5) (use (lt "yb" 4)) (use (ix "n" 5))))]
         [f (let-in (lt "f" 7) (fun (list y3) body) (use (lt "f" 7)))])
    (check-top! tops m 16 "lamHead"
                (fun (list b0 x1)
                     (eval-in (lt "h" 6) (pick b0 2 (use (hd "sinkU")))
                              (unl-in 6 9 (app-h (lt "h" 8) f (u x1)))))))
  (let* ([body (call (hd "inc") (u (lx "z" 4)))]
         [f (let-in (lt "f" 6) (fun (list (lx "y" 3) (lx "z" 4)) body) (use (lt "f" 6)))])
    (check-top! tops m 17 "lamPartial"
                (fun (list b0 x1)
                     (eval-in (lt "h" 5) (pick b0 2 (use (hd "sinkF")))
                              (lazy-in 5 8 (app-h (lt "h" 7) f (u x1)))))))
  ;; \b u -> … (let f = fun (y) y in f) u …: y is an Int#
  (let* ([u1 (ix "u" 1)]
         [y-fun (lambda (y f)
                  (let-in (lt "f" f) (fun (list (ix "y" y)) (use (ix "y" y)))
                          (use (lt "f" f))))]
         [ty-top (lambda (h y f a)
                   (fun (list b0 u1)
                        (eval-in (lt "h" h) (pick b0 2 (use (hd "sinkU")))
                                 (unl-in h a
                                         (app-h (lt "h" (+ f 1)) (y-fun y f) (u u1))))))])
    (check-top! tops m 18 "tyLamHead" (ty-top 5 4 6 8))
    (check-top! tops m 23 "repHead" (ty-top 6 5 7 9)))
  (check-top! tops m 19 "letUnl"
              (outer "sinkU" 4
                     (unl-in 4 5 (let-in (lx "y" 3) (thunk (call (hd "inc") (u x1)))
                                         (call (hd "unbox") (u (lx "y" 3)))))))
  (let* ([f3 (lx "f" 3)]
         [rec (list 'letrec (list (list 'bind f3 (thunk (use (hd "unbox")))))
                    (tail-force f3 (lt "y" 5)))])
    (check-top! tops m 20 "recHead"
                (outer "sinkU" 4 (unl-in 4 7 (app-h (lt "h" 6) rec (u x1))))))
  (check-top! tops m 21 "shadowL"
              (fun (list b0 x1)
                   (eval-in (lt "h" 5) (pick b0 2 (use (hd "sinkL")))
                            (lazy-in 5 7 (app-h (lt "h" 6) (use (hd "inc")) (u x1))))))
  (check-top! tops m 22 "shadowU"
              (fun (list b0 x1)
                   (eval-in (lt "h" 5) (pick b0 2 (use (hd "sinkU")))
                            (unl-in 5 7 (app-h (lt "h" 6) (use (hd "unbox")) (u x1))))))
  (check-equal! "Heads: twenty-four tops" 24 (length tops))
  (agree! "tests/lower/heads.vcore"))

;; labels.vcore: each label literal is a lit atom (S05.T01c). A top
;; that holds one is a caf, a thunk that builds the con or pap, also
;; under a cast (Note [Label atoms] in (vhc backend rep)).
(let* ([tops (lowered "tests/lower/labels.vcore")]
       [v (read-clean "tests/lower/labels.vcore")]
       [lbl (lambda (name fod) (list 'lit (list 'label name fod)))]
       [i0 (var-l "i" 0 'int #t)]
       [ui0 (list 'use i0)]
       [ptr (lambda (r name fod)
              (list 'let r (list 'con '(e "main" "Labels" "Ptr") (list (lbl name fod)))
                    (use r)))]
       [fun (lambda (body) (list 'fun (list i0) body #f))]
       [prim (lambda (op as eff) (list 'prim (list 'primop op) as eff #f))])
  (check-equal! "labels: the IR"
                (list
                 (list 'top (top "Labels" "flags" #f)
                       (list 'thunk (ptr (var-l "r" 0 'lifted #t) "RtsFlags" 'isdata)))
                 (list 'top (top "Labels" "finalizerFree" #f)
                       (list 'thunk (ptr (var-l "r" 2 'lifted #t) "free" 'isfunction)))
                 (list 'top (top "Labels" "caps" #t)
                       (fun (prim "indexWord32OffAddr#"
                                  (list (lbl "enabled_capabilities" 'isdata) ui0)
                                  'can_fail)))
                 (let ([a (var-l "a" 1 'addr #t)])
                   (list 'top (top "Labels" "user" #t)
                         (fun (list 'eval a
                                    (prim "plusAddr#"
                                          (list (lbl "RtsFlags" 'isdata)
                                                '(lit (num int 392)))
                                          'no_effect)
                                    (prim "indexInt8OffAddr#" (list (list 'use a) ui0)
                                          'can_fail)))))
                 (list 'top (top "Labels" "freeAgain" #t)
                       (fun (ptr (var-l "r" 1 'lifted #t) "free" 'isfunction)))
                 (list 'top (top "Labels" "flagsFn" #t)
                       (fun (list 'atom (lbl "RtsFlags" 'isfunction))))
                 (list 'top (top "Labels" "castFlags" #f)
                       (list 'thunk (ptr (var-l "r" 0 'lifted #t) "RtsFlags" 'isdata)))
                 (let ([a0 (var-l "a" 0 'addr #t)]
                       [r2 (var-l "r" 2 'lifted #t)])
                   (list 'top (top "Labels" "mk" #t)
                         (list 'fun (list a0 (var-l "i" 1 'int #t))
                               (list 'let r2
                                     (list 'con '(e "main" "Labels" "Ptr")
                                           (list (list 'use a0)))
                                     (use r2))
                               #f)))
                 (let ([p0 (var-l "p" 0 'lifted #t)])
                   (list 'top (top "Labels" "papFlags" #f)
                         (list 'thunk
                               (list 'let p0
                                     (list 'pap (top "Labels" "mk" #t)
                                           (list (lbl "RtsFlags" 'isdata)))
                                     (use p0))))))
                tops)
  (check-equal! "labels: label tops are cafs"
                '(("castFlags" . caf) ("finalizerFree" . caf) ("flags" . caf)
                  ("papFlags" . caf))
                (filter (lambda (p)
                          (memp (lambda (s) (string=? s (car p)))
                                '("flags" "finalizerFree" "castFlags" "papFlags")))
                        (iface-kinds v)))
  (agree! "tests/lower/labels.vcore"))

;; exprs.vcore: spin's local rec is a joinrec (only tail calls).
(let ([tops (map ir->datum
                 (ir:module-binds
                  (lower-with-stubs (with-binds (list (entry-of "spin"))))))]
      [x0 (lx "x" 0)])
  (check-equal! "Exprs: spin"
                (list (list 'top (top "Exprs" "spin" #t)
                            (fun (list x0)
                                 (joinrec-in
                                  (list (jbind (lt "go" 1) (list (lx "z" 2))
                                               (jump (lt "go" 1) (u (lx "z" 2)))))
                                  (jump (lt "go" 1) (u x0))))))
                tops))

;; Every reader fixture lowers, or raises an unsupported-until or an
;; unsupported-in-M2 error. They are not all lint-clean (externals cut
;; short), so some raise for a reason that is the fixture's (an Int
;; decl of kind Type, a synonym). fixture-errors lists the internal
;; errors a fixture causes: literals.vcore has I# and friends as
;; worker extids with no decl.
(define fixture-errors '(("literals.vcore" . "worker with no constructor")))
(for-each
 (lambda (f)
   (let* ([path (string-append "tests/core/sexp/pass/" f)]
          [msg (lower-message (read-ok path))]
          [known (assoc f fixture-errors)])
     (check! (string-append path ": lowers or is unsupported (" msg ")")
             (or (string=? msg "no error")
                 (starts-with? msg "unsupported in M2: ")
                 (and known (string=? msg (cdr known)))))))
 (filter (lambda (f) (string=? (path-extension f) "vcore"))
         (list-sort string<? (directory-list "tests/core/sexp/pass"))))

;;; Per-binding lowering

;; The top bind b with each rhs made a lam of the same binders over
;; 0#: it lowers, and callers see the same arity. A non-lifted top (an
;; Addr# string) stays as it is.
(define (stub b)
  (match b
    [(core:nonrec bndr rhs) (core:make-nonrec bndr (stub-rhs bndr rhs))]
    [(core:rec defs)
     (core:make-rec (map (lambda (d)
                           (core:make-def (core:def-bndr d)
                                          (stub-rhs (core:def-bndr d) (core:def-rhs d))))
                         defs))]))

(define (stub-rhs bndr rhs)
  (if (core:lifted? (core:id-rep bndr))
      (let-values ([(bndrs body) (peel rhs)])
        (let ([z (core:make-lit (core:make-num core:int 0))])
          (if (null? bndrs) z (core:make-lam bndrs z))))
      rhs))

;; The occ of the top bind b (a nonrec).
(define (bind-occ b)
  (match (core:id-name (core:nonrec-bndr b))
    [(core:e _ _ occ) occ]
    [(core:l occ _) occ]))

;; The occs of the tops of the bind b, one per def of a rec.
(define (bind-occs b)
  (match b
    [(core:nonrec _ _) (list (bind-occ b))]
    [(core:rec defs)
     (map (lambda (d)
            (match (core:id-name (core:def-bndr d))
              [(core:e _ _ occ) occ]
              [(core:l occ _) occ]))
          defs)]))

;; The value of the key occ in the alist al.
(define (lookup-occ occ al)
  (cdr (find (lambda (x) (string=? (car x) occ)) al)))

;; Calls (f b w m) for each entry b of v, in order: w is v with every
;; other entry stubbed, m its IR module or the message lowering raises.
;; A module that lowers must pass the IR lint and print back. Returns
;; the results, appended (each a list).
(define (each-entry v f)
  (let ([bs (cf:vcore-binds v)])
    (let loop ([rest bs])
      (if (null? rest)
          '()
          (let* ([b (car rest)]
                 [w (cf:vcore-with-binds
                     v (map (lambda (c) (if (eq? c b) c (stub c))) bs))]
                 [m (guard (c [(message-condition? c) (condition-message c)])
                      (lower-with-stubs w))])
            (unless (string? m) (lints-clean! (car (bind-occs b)) w m))
            (let ([r (f b w m)])
              (append r (loop (cdr rest)))))))))

;; Each top of v lowered with every other entry stubbed: its occ and
;; its IR top as a datum, or the message its entry raises. A rec gives
;; one per def. The tops of an entry are found by offset: an entry has
;; as many tops as defs. A module that lowers must pass the IR lint
;; (each-entry), and join-points is idempotent on it.
(define (lower-each v)
  (let ([offset 0])
    (each-entry
     v
     (lambda (b w m)
       (let* ([occs (bind-occs b)]
              [i offset])
         (set! offset (+ offset (length occs)))
         (unless (string? m) (idempotent! (car occs) m))
         (map (lambda (occ k)
                (cons occ (if (string? m)
                              m
                              (ir->datum (list-ref (ir:module-binds m) (+ i k))))))
              occs (iota (length occs))))))))

;;; Magic ids (Note [Magic ids])

;; magic.vcore: seq, coerce, unsafeCoerce#, the Prim atoms, the
;; DataToTag merge, the unsafe equality case, lazy and runRW#.
(define magic-tops (lowered "tests/lower/magic.vcore"))

;; A ghc-internal e name, as a datum.
(define (ghc-e m occ) (list 'e "ghc-internal" m occ))
(let* ([m "Magic"]
       [check! (lambda (i occ rhs) (check-top! magic-tops m i occ rhs))]
       [x0 (lx "x" 0)]
       [d0 (lx "d" 0)]
       [zero-lit '(atom (lit (num int 0)))]
       [box (fun (list x0) (eval-in (lt "y" 1) (use x0) zero-lit))]
       [dtt (lambda (occ)
              (fun (list x0)
                   (list 'prim (list 'primop occ) (list (u x0)) 'throws_exception #f)))]
       ;; \g -> g a, a bound to f first.
       [g-apply (lambda (h a f)
                  (fun (list (lx "g" 0))
                       (eval-in h (use (lx "g" 0)) (let-in a f (apply-ir h (u a))))))])
  (check! 0 "sq1" (fun (list x0 (lx "y" 1))
                       (eval-in (lt "a" 2) (use x0) (tail-force (lx "y" 1) (lt "y" 3)))))
  ;; In a lazy arg: a thunk.
  (check! 1 "sq2"
          (fun (list (lx "f" 0) (lx "x" 1) (lx "y" 2))
               (eval-in (lt "h" 3) (use (lx "f" 0))
                        (let-in (lx "a" 6)
                                (thunk (eval-in (lt "a" 4) (use (lx "x" 1))
                                                (tail-force (lx "y" 2) (lt "y" 5))))
                                (apply-ir (lt "h" 3) (u (lx "a" 6)))))))
  ;; seq c: an eta fun.
  (check! 2 "sq3"
          (fun (list (lx "g" 0) (lx "c" 1))
               (eval-in (lt "h" 2) (use (lx "g" 0))
                        (let-in (lt "a" 6)
                                (fun (list (lx "eta" 3))
                                     (eval-in (lt "a" 4) (use (lx "c" 1))
                                              (tail-force (lx "eta" 3) (lt "y" 5))))
                                (apply-ir (lt "h" 2) (u (lt "a" 6)))))))
  (check! 3 "sq4"
          (fun (list (lx "f" 0) (lx "x" 1))
               (eval-in (lt "y" 3)
                        (eval-in (lt "h" 2) (use (lx "f" 0))
                                 (apply-ir (lt "h" 2) (u (lx "x" 1))))
                        (tail-force (lx "x" 1) (lt "y" 4)))))
  (check! 4 "sq5"
          (fun (list x0 (lx "g" 1) (lx "y" 2))
               (eval-in (lt "a" 3) (use x0)
                        (eval-in (lt "h" 4) (use (lx "g" 1))
                                 (apply-ir (lt "h" 4) (u (lx "y" 2)))))))
  (check! 5 "sq6"
          (g-apply (lt "h" 1) (lt "a" 6)
                   (fun (list (lx "eta" 2) (lx "eta" 3))
                        (eval-in (lt "a" 4) (use (lx "eta" 2))
                                 (tail-force (lx "eta" 3) (lt "y" 5))))))
  (check! 6 "sqi"
          (fun (list x0 (ix "y" 1)) (eval-in (lt "a" 2) (use x0) (use (ix "y" 1)))))
  (check! 7 "co1" (fun (list d0 (lx "x" 1)) (tail-force (lx "x" 1) (lt "y" 2))))
  (check! 8 "co2"
          (fun (list d0 (lx "f" 1) (lx "x" 2))
               (eval-in (lt "h" 3) (use (lx "f" 1))
                        (apply-ir (lt "h" 3) (u (lx "x" 2))))))
  ;; coerce d: the identity, d goes.
  (check! 9 "co3"
          (fun (list d0 (lx "g" 1))
               (eval-in (lt "h" 2) (use (lx "g" 1))
                        (let-in (lt "a" 5)
                                (fun (list (lx "eta" 3))
                                     (tail-force (lx "eta" 3) (lt "y" 4)))
                                (apply-ir (lt "h" 2) (u (lt "a" 5)))))))
  (check! 10 "uc1" (fun (list x0) (tail-force x0 (lt "y" 1))))
  (check! 11 "rw"
          (fun (list (lx "g" 0))
               (eval-in (lt "h" 1) (use (lx "g" 0))
                        (list 'apply (lt "h" 1) '(void void void (lit nulladdr))))))
  ;; The DataToTag merge: the box rule, or the prim.
  (check! 12 "dti" box)
  (check! 13 "dtd" box)
  (check! 14 "dtb" (dtt "dataToTagSmall#"))
  (check! 15 "dt3" (dtt "dataToTagSmall#"))
  (check! 16 "dtbl" (dtt "dataToTagLarge#"))
  ;; The dict as a value: the eta fun, with the box rule.
  (check! 17 "dtv"
          (g-apply (lt "h" 1) (lt "a" 4)
                   (fun (list (lx "eta" 2))
                        (eval-in (lt "y" 3) (use (lx "eta" 2)) zero-lit))))
  ;; The unsafe equality case is its rhs; wild is the proof's var.
  (check! 18 "ue1" (fun (list x0) (tail-force x0 (lt "y" 3))))
  (check! 19 "ue2"
          (fun (list (lx "g" 0))
               (eval-in (lt "h" 3) (use (lx "g" 0))
                        (apply-ir (lt "h" 3)
                                  (u (list 'var (ghc-e "GHC.Internal.Unsafe.Coerce"
                                                       "unsafeEqualityProof")
                                           'lifted #f))))))
  (let ([magic (lambda (occ)
                 (list 'var (ghc-e "GHC.Internal.Magic" occ) 'lifted #f))])
    (check! 20 "lz" (fun (list x0)
                         (eval-in (lt "h" 1) (use (magic "lazy"))
                                  (apply-ir (lt "h" 1) (u x0)))))
    (check! 21 "rr" (fun (list (lx "f" 0))
                         (eval-in (lt "h" 1) (use (magic "runRW#"))
                                  (apply-ir (lt "h" 1) (u (lx "f" 0)))))))
  ;; A cast on the dict: the merge sees through it.
  (check! 22 "dtc" (dtt "dataToTagSmall#"))
  ;; Nested unsafe equality cases: both go.
  (check! 23 "ue3"
          (fun (list (lx "g" 0))
               (eval-in (lt "h" 5) (use (lx "g" 0))
                        (apply-ir (lt "h" 5)
                                  (u (list 'var (ghc-e "GHC.Internal.Unsafe.Coerce"
                                                       "unsafeEqualityProof")
                                           'lifted #f))))))
  (check-equal! "Magic: 24 tops" 24 (length magic-tops)))

;; unsafeCoerce# from Int to Int#: a rep change, unsupported in M2.
(let* ([v (read-clean "tests/lower/magic.vcore")]
       [tprom (lambda (occ args) (core:make-tprom (ghc "GHC.Internal.Types" occ) args))]
       [lrep (tprom "BoxedRep" (list (tprom "Lifted" '())))]
       [int-hash (core:make-tcon (ghc "GHC.Internal.Prim" "Int#") '())]
       [body (core:make-app (ghc-var "GHC.Internal.Unsafe.Coerce" "unsafeCoerce#")
                            (list (core:make-tyarg lrep)
                                  (core:make-tyarg (tprom "IntRep" '()))
                                  (core:make-tyarg int-ty) (core:make-tyarg int-hash)
                                  x-var))]
       [v2 (cf:vcore-with-binds v (list (lam-top body core:lifted)))])
  (check-equal! "unsafeCoerce# across reps" "unsupported in M2: unsafeCoerce# across reps"
                (lower-message v2)))

;;; Foreign calls (Note [Foreign calls])

;; The foreign op of a prim.
(define (foreign-op conv safety name reps res)
  (list 'foreign conv safety (list 'static name #t) reps res))

;; The op of a dynamic ccall.
(define (dynamic-op safety reps res)
  (list 'foreign 'ccall safety 'dynamic reps res))

;; The fun (ps) (prim op atoms read_write_effect #t).
(define (fcall-fun ps op atoms)
  (fun ps (list 'prim op atoms 'read_write_effect #t)))

;; The top of the under-applied fcall of GHC's $wccall = \ds -> fcall
;; ds: fun (ds) (let f = fun (eta) prim … in f). ds of rep.
(define (wccall-top m occ rep op)
  (let ([ds (var-l "ds" 0 rep #t)]
        [eta (var-l "eta" 1 'zero #t)])
    (list 'top (top m occ #t)
          (fun (list ds)
               (let-in (lt "f" 2) (fcall-fun (list eta) op (list (u ds) (u eta)))
                       (use (lt "f" 2)))))))

;; foreign.vcore: the calls M2 lowers, as a whole. fwrp's wrapper label
;; is a str of its signature, before the typestring "L" (Core order).
(let* ([ds (var-l "ds" 0 'double #t)]
       [s1 (var-l "s" 1 'zero #t)]
       [d-res '(tuple (zero double))]
       [m (lowered-module "tests/lower/foreign.vcore")])
  (check-equal! "Foreign: the strings" (map string->utf8 '("pure int > int" "L"))
                (ir:module-strings m))
  (check-equal! "Foreign"
                (list
                 (wccall-top "Foreign" "fsin" 'double
                             (foreign-op 'ccall 'unsafe "sin" '(double zero) d-res))
                 (list 'top (top "Foreign" "fcos" #t)
                       (fcall-fun (list ds s1)
                                  (foreign-op 'ccall 'safe "cos" '(double zero) d-res)
                                  (list (u ds) (u s1))))
                 ;; fdyn: the eta fun, the address first.
                 (let ([p (var-l "p" 0 'addr #t)]
                       [d1 (var-l "ds" 1 'double #t)]
                       [eta (var-l "eta" 2 'zero #t)])
                   (list 'top (top "Foreign" "fdyn" #t)
                         (fun (list p d1)
                              (let-in (lt "f" 3)
                                      (fcall-fun (list eta)
                                                 (dynamic-op 'safe '(addr double zero)
                                                             d-res)
                                                 (list (u p) (u d1) (u eta)))
                                      (use (lt "f" 3))))))
                 (let ([p (var-l "p" 0 'addr #t)]
                       [d1 (var-l "ds" 1 'double #t)]
                       [s2 (var-l "s" 2 'zero #t)])
                   (list 'top (top "Foreign" "fdynu" #t)
                         (fcall-fun (list p d1 s2)
                                    (dynamic-op 'unsafe '(addr double zero) d-res)
                                    (list (u p) (u d1) (u s2)))))
                 (let ([a (var-l "a" 0 'addr #t)])
                   (list 'top (top "Foreign" "fpan" #t)
                         (fcall-fun (list a s1)
                                    (foreign-op 'primcall 'safe "stg_paniczh" '(addr zero)
                                                '(tuple (zero zero)))
                                    (list (u a) (u s1)))))
                 (let ([x (var-l "x" 0 'int #t)])
                   (list 'top (top "Foreign" "fprc" #t)
                         (fcall-fun (list x)
                                    (foreign-op 'primcall 'safe "stg_vhcProbe"
                                                '(int) 'int)
                                    (list (u x)))))
                 ;; fwrp: createAdjustor sp (str 0) (str 1) s
                 (let ([sp (var-l "sp" 0 'addr #t)]
                       [s (var-l "s" 1 'zero #t)])
                   (list 'top (top "Foreign" "fwrp" #t)
                         (fcall-fun (list sp s)
                                    (foreign-op 'ccall 'unsafe "createAdjustor"
                                                '(addr addr addr zero)
                                                '(tuple (zero addr)))
                                    (list (u sp) '(str 0) '(str 1) (u s))))))
                (map ir->datum (ir:module-binds m))))

;; wrappers.vcore: one fwrapper per kind of token. Each label is a str
;; of its signature, in Core order; w8's TYPE is w0's, so it shares its
;; string.
(let* ([m (lowered-module "tests/lower/wrappers.vcore")]
       [tops (map ir->datum (ir:module-binds m))])
  (check-equal! "Wrappers: the signatures"
                (map string->utf8
                     '("io int32 > int32" "pure double > double" "io bool > bool"
                       "io word32 > word32" "io > void" "io addr addr > int32"
                       "io addr addr word8 float int > int" "pure int > void"))
                (ir:module-strings m))
  (for-each
   (lambda (k n)
     (let ([occ (string-append "w" (number->string n))]
           [g (var-l "g" 0 'lifted #f)])
       (check-equal! (string-append "Wrappers: " occ)
                     (list 'top (top "Wrappers" occ #t)
                           (fun1 g (eval-in (lt "h" 1) (use g)
                                            (apply-ir (lt "h" 1) (list 'str k)))))
                     (list-ref tops n))))
   '(0 1 2 3 4 5 6 7 0)
   (iota 9)))

;; unsupported.vcore: one unsupported construct per top, each lowered
;; with the others stubbed. The fexports are left out here: each one
;; is lowered alone below.
(let ([res (lower-each
            (cf:vcore-with-fexports (read-clean "tests/lower/unsupported.vcore") '()))]
      [expect
       (list
        (cons "fcap" "unsupported in M2: dynamic capi foreign call")
        (cons "fdynd" "unsupported in M2: dynamic foreign call with no Addr# first arg")
        (cons "fval" "unsupported in M2: foreign import of the value errno")
        (cons "fwtv" (string-append "unsupported in M2: foreign import wrapper "
                                    "zdmainzdForeignzdForeignzuwTv: no C type for "
                                    "(tv (l \"a\" 0))"))
        (cons "fwlev" (string-append "unsupported in M2: foreign import wrapper "
                                     "zdmainzdForeignzdForeignzuwLev: no C type for "
                                     "(tcon (e \"ghc-internal\" \"GHC.Internal.Types\""
                                     " \"Levity\"))"))
        (cons "fwprm" (string-append "unsupported in M2: foreign import wrapper "
                                     "zdmainzdForeignzdForeignzuwPrm: no C type for "
                                     "(tcon (e \"ghc-internal\" \"GHC.Internal.Prim\""
                                     " \"Int#\"))"))
        (cons "fwres" (string-append "unsupported in M2: foreign import wrapper "
                                     "zdmainzdForeignzdForeignzuwRes: no C type for "
                                     "(tcon (e \"ghc-internal\" \"GHC.Internal.Types\""
                                     " \"List\") (tcon (e \"ghc-internal\""
                                     " \"GHC.Internal.Types\" \"Int\")))"))
        (cons "xarg" "no error")
        (cons "xres" "no error")
        (cons "xname" "no error"))])
  (check-equal! "Unsupported: the tops" (map car expect) (map car res))
  (for-each (lambda (e r)
              (check-equal! (string-append "Unsupported: " (car e)) (cdr e)
                            (if (string? (cdr r)) (cdr r) "no error")))
            expect res))

;; unsupported.vcore's fexports, each alone: the diag is at the index
;; of the entry that binds its NAME (xarg, xres and xname are the
;; last three entries), so at its binder's line.
(let* ([v (read-clean "tests/lower/unsupported.vcore")]
       [n (length (cf:vcore-binds v))]
       ;; Every entry stubbed, so only the fexport can raise.
       [w (cf:vcore-with-binds v (map stub (cf:vcore-binds v)))]
       ;; try-lower-vcore on u with the fexports fxs.
       [result-of (lambda (u fxs)
                    (match (try-lower-with-stubs (cf:vcore-with-fexports u fxs))
                      [(lower:lowered _) (list 'lowered)]
                      [(lower:unsupported k message) (list 'unsupported k message)]))]
       [result (lambda (fx) (result-of w (list fx)))]
       [fxs (cf:vcore-fexports v)]
       [xname (list-ref fxs 2)]
       [m2 (lambda (what) (string-append "unsupported in M2: " what))]
       [expect
        (list (list 'unsupported (- n 3)
                    (m2 (string-append "foreign export x_arg: no C type for (tcon (e "
                                       "\"ghc-internal\" \"GHC.Internal.Types\""
                                       " \"Levity\"))")))
              (list 'unsupported (- n 2)
                    (m2 (string-append "foreign export x_res: no C type for (tcon (e "
                                       "\"ghc-internal\" \"GHC.Internal.Types\""
                                       " \"List\") (tcon (e \"ghc-internal\""
                                       " \"GHC.Internal.Types\" \"Int\")))")))
              (list 'unsupported (- n 1)
                    (m2 "foreign export C name not an ASCII C identifier: a.b")))])
  (check-equal! "Unsupported: three fexports" 3 (length fxs))
  (for-each (lambda (fx e)
              (check-equal! (string-append "Unsupported: fexport "
                                           (core:fexport-cname fx))
                            e (result fx)))
            fxs expect)
  ;; Two bad fexports: the first in vcore order gives the diag.
  (check-equal! "Unsupported: two bad fexports, xarg first" (car expect)
                (result-of w (list (car fxs) xname)))
  (check-equal! "Unsupported: two bad fexports, xname first" (caddr expect)
                (result-of w (list xname (car fxs))))
  ;; A bad entry and a bad fexport: the entries are lowered first, so
  ;; the entry's diag wins (fcap, entry 0).
  (check-equal! "Unsupported: a bad entry and a bad fexport"
                (list 'unsupported 0 (m2 "dynamic capi foreign call"))
                (result-of v (list xname)))
  ;; A C name with a reserved prefix, which only stubs use.
  (for-each (lambda (cname)
              (check-equal! (string-append "Unsupported: fexport " cname)
                            (list 'unsupported (- n 1)
                                  (m2 (string-append "foreign export C name with a"
                                                     " reserved prefix: " cname)))
                            (result (core:fexport-with-cname xname cname))))
            '("vhc_capi_x" "vhc_export_main_Foreign_0")))

;; Helpers of the reppoly and cont blocks below.
(define (zero-l occ n) (var-l occ n 'zero #t))
(define (int-l occ n) (var-l occ n 'int #t))
(define (int-lit k) (list 'lit (list 'num 'int k)))
;; (# s, x #)
(define (vals-of s x) (list 'values (list (u s) x)))
(define (prim-call occ as eff ool) (list 'prim (list 'primop occ) as eff ool))
;; let-values (s1, i) = rhs in eval a = i +# 1# in (# s1, a #)
(define (bump-ir s1 i1 an rhs)
  (list 'let-values (list (zero-l "s1" s1) (int-l "i" i1)) rhs
        (list 'eval (int-l "a" an)
              (prim-call "+#" (list (u (int-l "i" i1)) (int-lit 1)) 'no_effect #f)
              (vals-of (zero-l "s1" s1) (u (int-l "a" an))))))

;; reppoly.vcore: rep-polymorphic primop results, one value, as GHC
;; (#21868). Each top lowered with the others stubbed: cTwo gives the
;; diag.
(let* ([res (lower-each (read-clean "tests/lower/reppoly.vcore"))]
       [m "Reppoly"]
       ;; Short local names for the helpers above, so the body reads as before.
       [z zero-l]
       [a (lambda (n) (var-l "a" n 'lifted #t))]
       [int int-lit]
       [vals vals-of]
       [prim prim-call]
       ;; let a = \s -> (# s, k #) in body
       [io-let (lambda (an sn k body)
                 (list 'let (a an)
                       (fun (list (z "s" sn)) (vals (z "s" sn) (int k)))
                       body))]
       ;; let a = \e s -> (# s, k #) in body
       [h-let (lambda (an en sn k body)
                (list 'let (a an)
                      (fun (list (var-l "e" en 'lifted #f) (z "s" sn))
                           (vals (z "s" sn) (int k)))
                      body))]
       ;; catch# a1 a2 s0, after the two lets
       [catch (lambda (a1 a2)
                (io-let a1 1 1
                        (h-let a2 2 3 2
                               (prim "catch#" (list (u (a a1)) (u (a a2)) (u (z "s" 0)))
                                     'read_write_effect #t))))]
       [keep (lambda (an)
               (io-let an 2 3
                       (prim "keepAlive#"
                             (list (u (var-l "x" 0 'lifted #f)) (u (z "s" 1)) (u (a an)))
                             'read_write_effect #t)))]
       [bump bump-ir]
       [x-s (list (var-l "x" 0 'lifted #f) (z "s" 1))]
       [expect
        (list
         (cons "cInt" (list 'top (top m "cInt" #t) (fun (list (z "s" 0)) (catch 4 5))))
         (cons "cBound" (list 'top (top m "cBound" #t)
                              (fun (list (z "s" 0)) (bump 5 6 9 (catch 7 8)))))
         (cons "kTup" (list 'top (top m "kTup" #t) (fun x-s (keep 3))))
         (cons "kBound" (list 'top (top m "kBound" #t) (fun x-s (bump 4 5 7 (keep 6)))))
         ;; raise# at a rep variable, in tail: the prim, no tail force.
         (cons "err" (list 'top (top m "err" #t)
                           (fun (list (var-l "e" 4 'lifted #f))
                                (prim "raise#" (list (u (var-l "e" 4 'lifted #f)))
                                      'throws_exception #t))))
         (cons "cTwo" (string-append "unsupported in M2: catch# with a result of more "
                                     "than one value (#21868)")))])
  (check-equal! "Reppoly: the tops" (map car expect) (map car res))
  (for-each (lambda (e r)
              (check-equal! (string-append "Reppoly: " (car e)) (cdr e) (cdr r)))
            expect res))

;; cont.vcore: the continuation primops. Each top lowered with the
;; others stubbed: cTwo gives the diag. The two newPromptTag# calls of
;; tags take the same token and stay two prims.
(let* ([res (lower-each (read-clean "tests/lower/cont.vcore"))]
       [m "Cont"]
       [z zero-l]
       [unl (lambda (occ n) (var-l occ n 'unlifted #t))]
       [lz (lambda (occ n) (var-l occ n 'lifted #f))]
       [rw (lambda (occ as) (prim-call occ as 'read_write_effect #t))]
       [new-tag (rw "newPromptTag#" (list (u (z "s" 0))))]
       ;; \t x s, x named occ
       [t-x-s (lambda (occ) (list (unl "t" 0) (lz occ 1) (z "s" 2)))]
       [prompt (rw "prompt#" (list (u (unl "t" 0)) (u (lz "m" 1)) (u (z "s" 2))))]
       ;; let a = \k s1 -> (# s1, d #) in control0# t a s
       [control (lambda (an)
                  (let ([a (var-l "a" an 'lifted #t)])
                    (list 'let a
                          (fun (list (lz "k" 3) (z "s1" 4))
                               (vals-of (z "s1" 4) (u (lz "d" 1))))
                          (rw "control0#" (list (u (unl "t" 0)) (u a) (u (z "s" 2)))))))]
       [expect
        (list
         (cons "tags"
               (list 'top (top m "tags" #t)
                     (fun (list (z "s" 0))
                          (list 'let-values (list (z "s1" 2) (unl "x" 3)) new-tag
                                (list 'let-values (list (z "s1" 5) (unl "x" 6)) new-tag
                                      (list 'values (list (u (z "s1" 5)) (u (unl "x" 3))
                                                          (u (unl "x" 6)))))))))
         ;; In tail: m is not forced.
         (cons "pTail" (list 'top (top m "pTail" #t) (fun (t-x-s "m") prompt)))
         (cons "pBound"
               (list 'top (top m "pBound" #t)
                     (fun (t-x-s "m")
                          (list 'let-values (list (z "s1" 4) (lz "x" 5)) prompt
                                (list 'eval (var-l "b" 6 'lifted #t)
                                      (list 'atom (u (lz "x" 5)))
                                      (list 'eval (int-l "i" 7)
                                            (list 'atom (u (var-l "b" 6 'lifted #t)))
                                            (list 'eval (int-l "a" 8)
                                                  (prim-call "+#" (list (u (int-l "i" 7))
                                                                        (int-lit 1))
                                                             'no_effect #f)
                                                  (vals-of (z "s1" 4)
                                                           (u (int-l "a" 8))))))))))
         ;; One value at Int#, in tail.
         (cons "cTail" (list 'top (top m "cTail" #t) (fun (t-x-s "d") (control 5))))
         ;; Bound: the let-values of one value.
         (cons "cBound" (list 'top (top m "cBound" #t)
                              (fun (t-x-s "d") (bump-ir 6 7 9 (control 8)))))
         (cons "cTwo" (string-append "unsupported in M2: control0# with a result of more "
                                     "than one value (#21868)")))])
  (check-equal! "Cont: the tops" (map car expect) (map car res))
  (for-each (lambda (e r)
              (check-equal! (string-append "Cont: " (car e)) (cdr e) (cdr r)))
            expect res))

;; FFI.vcore, real GHC output, binding by binding: the $wccall workers
;; and the probe primcall are prims (each safety kept); labels are lit
;; atoms; $wccall_5 is a dynamic ccall (an eta fun, the address
;; first); mkCb is bindIO of newStablePtr and a fun that calls
;; createAdjustor with the signature as a str; the rest
;; lowers (the c_* wrappers bind the (# State#, a #) result with
;; let-values).
;; $trModule is a CAF: TrNameS of a str is no atom (no hoisting).
(let* ([v (read-ok "tests/core/golden/main/FFI.vcore")]
       [res (lower-each v)]
       [wc (lambda (occ rep safety name)
             (wccall-top "FFI" occ rep
                         (foreign-op 'ccall safety name (list rep 'zero)
                                     (list 'tuple (list 'zero rep)))))]
       [m2 (lambda (what) (string-append "unsupported in M2: " what))]
       ;; A caf: r = Con &name in r.
       [label-caf (lambda (occ con name fod)
                    (let ([r (var-l "r" 0 'lifted #t)])
                      (list 'top (top "FFI" occ #f)
                            (list 'thunk
                                  (list 'let r
                                        (list 'con
                                              (list 'e "ghc-internal" "GHC.Internal.Ptr" con)
                                              (list (list 'lit (list 'label name fod))))
                                        (use r))))))]
       [rest '("c_cos" "c_sleep" "c_stdcos" "c_tan" "c_labs"
               "twice" "$fstableZC1ZCmainZCFFIZCtwice" "neg"
               "$fstableZC0ZCmainZCFFIZCneg")]
       [ds (lambda (n rep) (var-l "ds" n rep #t))]
       ;; c_sin: D# ds8 = ds; let-values (ds10 ds11) = $wccall ds8
       ;; realWorld# (over-applied: $wccall has one param); D# ds11.
       [c-sin
        (list 'top (top "FFI" "c_sin" #t)
              (fun1 (lx "ds" 6)
                    (eval-in (lt "ds" 7) (use (lx "ds" 6))
                             (eval-in (ds 8 'double) (use (lt "ds" 7))
                                      (list 'let-values
                                            (list (ds 10 'zero) (ds 11 'double))
                                            (eval-in (lt "r" 12)
                                                     (call (top "FFI" "$wccall" #t)
                                                           (u (ds 8 'double)))
                                                     (apply-ir (lt "r" 12) 'void))
                                            (let-in (lt "r" 13)
                                                    (con-ir
                                                     (ghc-e "GHC.Internal.Types" "D#")
                                                     (u (ds 11 'double)))
                                                    (use (lt "r" 13))))))))]
       ;; c_intMax: the capi value INT_MAX applied to realWorld#, boxed.
       [c-int-max
        (list 'top (top "FFI" "c_intMax" #f)
              (thunk
               (list 'let-values (list (ds 4 'zero) (ds 5 'int32))
                     (list 'prim
                           (foreign-op 'ccall 'safe "vhc_capi_main_FFI_0" '(zero)
                                       '(tuple (zero int32)))
                           '(void) 'read_write_effect #t)
                     (let-in (lt "r" 6)
                             (con-ir (ghc-e "GHC.Internal.Int" "I32#") (u (ds 5 'int32)))
                             (use (lt "r" 6))))))]
       ;; callCb: an IO fun of ds16 (State#) returns values of the
       ;; zero leaf and an I32#.
       [call-cb
        (list 'top (top "FFI" "callCb" #t)
              (fun (list (lx "ds" 10) (lx "ds" 11))
                   (eval-in
                    (lt "ds" 12) (use (lx "ds" 10))
                    (eval-in
                     (ds 13 'addr) (use (lt "ds" 12))
                     (eval-in
                      (lt "ds" 14) (use (lx "ds" 11))
                      (eval-in
                       (ds 15 'int32) (use (lt "ds" 14))
                       (let-in
                        (lt "f" 20)
                        (fun1 (ds 16 'zero)
                              (list 'let-values (list (ds 18 'zero) (ds 19 'int32))
                                    (eval-in (lt "r" 21)
                                             (call (top "FFI" "$wccall_5" #t)
                                                   (u (ds 13 'addr)) (u (ds 15 'int32)))
                                             (apply-ir (lt "r" 21) (u (ds 16 'zero))))
                                    (let-in (lt "a" 22)
                                            (con-ir (ghc-e "GHC.Internal.Int" "I32#")
                                                    (u (ds 19 'int32)))
                                            (list 'values
                                                  (list (u (ds 18 'zero))
                                                        (u (lt "a" 22)))))))
                        (use (lt "f" 20)))))))))]
       ;; mkCb: bindIO (newStablePtr ds0) (\ds1 -> case ds1 of
       ;; StablePtr ds3 -> \ds4 -> case createAdjustor ds3 sig "W"# ds4
       ;; of (# ds6, ds7 #) -> (# ds6, FunPtr ds7 #)). Lowered alone,
       ;; so sig is str 0 and "W" str 1.
       [mk-cb
        (let ([d0 (lx "ds" 0)]
              [d1 (lx "ds" 1)]
              [d4 (ds 4 'zero)]
              [h8 (lt "h" 8)]
              [a10 (lx "a" 10)])
          (list 'top (top "FFI" "mkCb" #t)
                (fun1 d0
                      (eval-in
                       h8
                       (use (list 'var (ghc-e "GHC.Internal.Base" "bindIO") 'lifted #f))
                       (let-in
                        a10
                        (thunk (eval-in (lt "h" 9)
                                        (use (list 'var (ghc-e "GHC.Internal.Stable"
                                                               "newStablePtr")
                                                   'lifted #f))
                                        (apply-ir (lt "h" 9) (u d0))))
                        (let-in
                         (lt "a" 13)
                         (fun1 d1
                               (eval-in
                                (lt "ds" 2) (use d1)
                                (eval-in
                                 (ds 3 'addr) (use (lt "ds" 2))
                                 (let-in
                                  (lt "f" 11)
                                  (fun1 d4
                                        (list 'let-values (list (ds 6 'zero) (ds 7 'addr))
                                              (list 'prim
                                                    (foreign-op 'ccall 'unsafe
                                                                "createAdjustor"
                                                                '(addr addr addr zero)
                                                                '(tuple (zero addr)))
                                                    (list (u (ds 3 'addr)) '(str 0)
                                                          '(str 1) (u d4))
                                                    'read_write_effect #t)
                                              (let-in (lt "a" 12)
                                                      (con-ir (ghc-e "GHC.Internal.Ptr"
                                                                     "FunPtr")
                                                              (u (ds 7 'addr)))
                                                      (list 'values
                                                            (list (u (ds 6 'zero))
                                                                  (u (lt "a" 12)))))))
                                  (use (lt "f" 11))))))
                         (apply-ir h8 (u a10) (u (lt "a" 13)))))))))]
       [expect
        (list (cons "$trModule"
                    (let ([a0 (lt "a" 0)]
                          [a1 (lt "a" 1)]
                          [r2 (lt "r" 2)]
                          [trn (ghc-e "GHC.Internal.Types" "TrNameS")]
                          [mdl (ghc-e "GHC.Internal.Types" "Module")])
                      (list 'top (top "FFI" "$trModule" #f)
                            (thunk (let-in a0 (con-ir trn '(str 0))
                                           (let-in a1 (con-ir trn '(str 1))
                                                   (let-in r2 (con-ir mdl (u a0) (u a1))
                                                           (use r2))))))))
              (cons "$wccall" (wc "$wccall" 'double 'unsafe "sin"))
              (cons "c_sin" c-sin)
              (cons "$wccall_1" (wc "$wccall_1" 'double 'safe "cos"))
              (cons "$wccall_2" (wc "$wccall_2" 'word32 'interruptible "sleep"))
              (cons "$wccall_3" (wc "$wccall_3" 'double 'safe "cos"))
              ;; capi: each entry is lowered alone, so each stub is K 0.
              (cons "$wccall_4" (wc "$wccall_4" 'double 'safe "vhc_capi_main_FFI_0"))
              (cons "c_intMax" c-int-max)
              ;; Labels (S05.T01c): cafs that build the con.
              (cons "p_free" (label-caf "p_free" "FunPtr" "free" 'isfunction))
              (cons "p_environ" (label-caf "p_environ" "Ptr" "environ" 'isdata))
              (cons "$wccall_5"
                    (let ([d0 (ds 0 'addr)]
                          [d1 (ds 1 'int32)]
                          [eta (var-l "eta" 2 'zero #t)])
                      (list 'top (top "FFI" "$wccall_5" #t)
                            (fun (list d0 d1)
                                 (let-in (lt "f" 3)
                                         (fcall-fun (list eta)
                                                    (dynamic-op 'safe '(addr int32 zero)
                                                                '(tuple (zero int32)))
                                                    (list (u d0) (u d1) (u eta)))
                                         (use (lt "f" 3)))))))
              (cons "callCb" call-cb)
              (cons "mkCb" mk-cb)
              (cons "c_prim"
                    (let ([ds (var-l "ds" 0 'int #t)])
                      (list 'top (top "FFI" "c_prim" #t)
                            (fcall-fun (list ds)
                                       (foreign-op 'primcall 'safe "stg_vhcProbe"
                                                   '(int) 'int)
                                       (list (u ds))))))
              (cons "$wccall_6" (wc "$wccall_6" 'int 'unsafe "labs")))])
  (check-equal! "FFI: the tops" (list-sort string<? (append (map car expect) rest))
                (list-sort string<? (map car res)))
  (for-each (lambda (e) (check-equal! (string-append "FFI: " (car e)) (cdr e)
                                      (lookup-occ (car e) res)))
            expect)
  (for-each (lambda (occ) (check! (string-append "FFI: " occ " lowers")
                                  (pair? (lookup-occ occ res))))
            rest))

;; FFI.vcore as a whole: mkCb's signature comes after $trModule's two
;; strings, then its typestring.
(check-equal! "FFI: the strings"
              (map string->utf8 '("main" "FFI" "io int32 > int32" "W"))
              (ir:module-strings
               (lower-with-stubs (read-ok "tests/core/golden/main/FFI.vcore"))))

;;; capi calls (Note [capi calls])

;; The foreign ops in the datum d, in order.
(define (foreign-ops d)
  (cond
    [(and (pair? d) (eq? (car d) 'foreign)) (list d)]
    [(pair? d) (apply append (map foreign-ops d))]
    [else '()]))

;; capi.vcore: each capi call is a ccall of its stub; the entries in K
;; order, one per distinct (label, header, isfun, C reps).
(let* ([m (lowered-module "tests/lower/capi.vcore")]
       [tops (map ir->datum (ir:module-binds m))]
       [stub (lambda (k) (string-append "vhc_capi_main_Capi_" (number->string k)))]
       [op (lambda (safety k args res)
             (foreign-op 'ccall safety (stub k) args (list 'tuple (list 'zero res))))]
       [expect
        (list (cons "fcntl3" (op 'unsafe 0 '(int32 int32 int64 zero) 'int32))
              (cons "fcntl2" (op 'unsafe 1 '(int32 int32 zero) 'int32))
              (cons "writeU" (op 'unsafe 2 '(int32 addr word64 zero) 'int64))
              (cons "writeS" (op 'safe 2 '(int32 addr word64 zero) 'int64))
              (cons "readH" (op 'safe 3 '(int32 addr word64 zero) 'int64))
              (cons "readU" (op 'unsafe 4 '(int32 addr word64 zero) 'int64))
              (cons "isDir" (op 'unsafe 5 '(word32 zero) 'int32))
              (cons "seekEnd" (op 'unsafe 6 '(zero) 'int32))
              (cons "cpuClock" (op 'unsafe 7 '(zero) 'word64))
              (cons "sigEmpty" (op 'unsafe 8 '(addr zero) 'int32))
              (cons "lseekI" (op 'interruptible 9 '(int32 int64 int32 zero) 'int64))
              (cons "isDirF" (op 'unsafe 5 '(word32 zero) 'int32)))])
  (check-equal! "Capi: the tops" (map car expect)
                (map (lambda (t) (cadddr (cadr (cadr t)))) tops))
  (for-each (lambda (e t)
              (check-equal! (string-append "Capi: " (car e)) (list (cdr e))
                            (foreign-ops t)))
            expect tops)
  (check-equal! "Capi: the entries"
                '((capi_entry "fcntl" "HsBase.h" #t (int32 int32 int64) int32)
                  (capi_entry "fcntl" "HsBase.h" #t (int32 int32) int32)
                  (capi_entry "write" "HsBase.h" #t (int32 addr word64) int64)
                  (capi_entry "read" "HsBase.h" #t (int32 addr word64) int64)
                  (capi_entry "read" "unistd.h" #t (int32 addr word64) int64)
                  (capi_entry "S_ISDIR" "sys/stat.h" #t (word32) int32)
                  (capi_entry "SEEK_END" "stdio.h" #f () int32)
                  (capi_entry "CLOCK_PROCESS_CPUTIME_ID" "time.h" #f () word64)
                  (capi_entry "sigemptyset" "signal.h" #t (addr) int32)
                  (capi_entry "lseek" "unistd.h" #t (int32 int64 int32) int64))
                (ir->datum (ir:module-capis m)))
  (check-equal! "Capi: the iface's capi flag" #t
                (iface:iface-capi (ir->iface m 0 0)))
  (check-equal! "Capi: no capi flag without entries" #f
                (iface:iface-capi (ir->iface (ir:module-with-capis m '()) 0 0))))

;;; Foreign exports (Note [Foreign exports])

;; The lines of the IR text of m that start with (fexport, as datums.
(define (fexport-lines m)
  (map (lambda (l) (read (open-string-input-port l)))
       (filter (lambda (l) (starts-with? l "(fexport "))
               (split-lines (call-with-string-output-port
                             (lambda (p) (print-ir-module p m)))))))

;; Is the binder of each fexport entry of m the var record of its top?
(define (fexport-binders-are-tops? m)
  (for-all (lambda (x)
             (exists (lambda (t) (eq? (ir:top-bndr t) (ir:fexport_entry-bndr x)))
                     (ir:module-binds m)))
           (ir:module-fexports m)))

;; fexports.vcore: one entry per fexport, in vcore order, each binder
;; the var of its top. The module has no capi entry, but its capi flag
;; is #t: it has a stub.
(let* ([m (lowered-module "tests/lower/fexports.vcore")]
       [f (lambda (n) (top "Fexports" (string-append "f" (number->string n)) #t))]
       [r (lambda (rep) (list 'c_rep rep))]
       [x (lambda (cname args res io n) (list 'fexport_entry cname args res io (f n)))])
  (check-equal! "Fexports: the entries"
                (list (x "fx_i32" (list (r 'int32)) (r 'int32) #t 0)
                      (x "fx_dbl" (list (r 'double)) (r 'double) #f 1)
                      (x "fx_bool" '(c_bool) 'c_bool #t 2)
                      (x "fx_char" (list (r 'word32)) (r 'word32) #t 3)
                      (x "fx_unit" '() #f #t 4)
                      (x "fx_ptrs" (list (r 'addr) (r 'addr)) (r 'int32) #t 5)
                      (x "fx_mixed"
                         (list (r 'addr) (r 'addr) (r 'word8) (r 'float) (r 'int))
                         (r 'int) #t 6)
                      (x "fx_pure_unit" (list (r 'int)) #f #f 7)
                      (x "fx_ints" (map r '(int8 int16 int64 word word16 word32 word64))
                         (r 'word64) #t 8)
                      (x "fx_const" '() (r 'int) #f 9))
                (ir->datum (ir:module-fexports m)))
  (check! "Fexports: each binder is its top's var" (fexport-binders-are-tops? m))
  (check-equal! "Fexports: no capi entries, no strings" '(() ())
                (list (ir:module-capis m) (ir:module-strings m)))
  (check-equal! "Fexports: the IR lines"
                (list (list 'fexport 0 "fx_i32" '(int32) 'int32 #t (f 0))
                      (list 'fexport 2 "fx_bool" '(bool) 'bool #t (f 2))
                      (list 'fexport 4 "fx_unit" '() #f #t (f 4)))
                (let ([ls (fexport-lines m)])
                  (list (list-ref ls 0) (list-ref ls 2) (list-ref ls 4))))
  (check-equal! "Fexports: the iface's capi flag" #t
                (iface:iface-capi (ir->iface m 0 0)))
  (check-equal! "Fexports: no capi flag without entries" #f
                (iface:iface-capi (ir->iface (ir:module-with-fexports m '()) 0 0))))

;; FFI.vcore, real GHC output: its two fexports, vhc_twice pure at K 0
;; and vhc_neg in IO at K 1, each on its $fstable binder. Their lines
;; come after the capi lines.
(let* ([m (lower-with-stubs (read-ok "tests/core/golden/main/FFI.vcore"))]
       [b (lambda (occ) (list 'var (list 'e "main" "FFI" occ) 'lifted #f))]
       [twice (b "$fstableZC1ZCmainZCFFIZCtwice")]
       [neg (b "$fstableZC0ZCmainZCFFIZCneg")])
  (check-equal! "FFI: the fexports"
                (list (list 'fexport_entry "vhc_twice" '((c_rep int32)) '(c_rep int32) #f
                            twice)
                      (list 'fexport_entry "vhc_neg" '((c_rep int)) '(c_rep int) #t neg))
                (ir->datum (ir:module-fexports m)))
  (check! "FFI: each binder is its top's var" (fexport-binders-are-tops? m))
  (check-equal! "FFI: the IR lint" '()
                (lint-lines (read-ok "tests/core/golden/main/FFI.vcore") m))
  (check-equal! "FFI: the fexport lines"
                (list (list 'fexport 0 "vhc_twice" '(int32) 'int32 #f twice)
                      (list 'fexport 1 "vhc_neg" '(int) 'int #t neg))
                (fexport-lines m))
  (check! "FFI: the fexport lines come after the capi lines"
          (let ([ls (split-lines (call-with-string-output-port
                                  (lambda (p) (print-ir-module p m))))])
            (let loop ([ls ls] [seen-fexport? #f])
              (cond
                [(null? ls) seen-fexport?]
                [(starts-with? (car ls) "(fexport ") (loop (cdr ls) #t)]
                [(starts-with? (car ls) "(capi ")
                 (and (not seen-fexport?) (loop (cdr ls) #f))]
                [else (loop (cdr ls) seen-fexport?)])))))

;; b, a nonrec \xs -> fcall … xs, with f applied to its fcall.
(define (map-fcall f b)
  (let* ([rhs (core:nonrec-rhs b)]
         [body (core:lam-body rhs)])
    (core:nonrec-with-rhs
     b (core:lam-with-body rhs (core:app-with-fn body (f (core:app-fn body)))))))

;; A capi call that is not right: a bad header is a diag, a value with
;; args an internal error. fcntl3 alone, its fcall changed.
(let* ([v (read-clean "tests/lower/capi.vcore")]
       [b (car (cf:vcore-binds v))]
       [with-fcall
        (lambda (f)
          (cf:vcore-with-binds
           v (list (map-fcall f b))))])
  (check-equal! "Capi: a bad header" "unsupported in M2: capi header a\"b.h"
                (lower-message
                 (with-fcall (lambda (c) (core:fcall-with-header c "a\"b.h")))))
  (check-equal! "Capi: an empty header" "unsupported in M2: capi header "
                (lower-message (with-fcall (lambda (c) (core:fcall-with-header c "")))))
  (check-equal! "Capi: no header is fine" "no error"
                (lower-message (with-fcall (lambda (c) (core:fcall-with-header c #f)))))
  (check-equal! "Capi: a label that is no C identifier"
                "unsupported in M2: capi label a.b"
                (lower-message
                 (with-fcall (lambda (c)
                               (core:fcall-with-target c (core:make-static "a.b" #t))))))
  (check-equal! "Capi: a value with args" "capi value import with args"
                (lower-message
                 (with-fcall
                  (lambda (c)
                    (core:fcall-with-target c (core:make-static "fcntl" #f)))))))

(define (vals . as) (list 'values as))
(define (lv bs rhs body) (list 'let-values bs rhs body))
(define (prim-ir name as effect) (list 'prim (list 'primop name) as effect #f))
(define i-hash-e (ghc-e "GHC.Internal.Types" "I#"))
;; An own e name of the module m, as a datum.
(define (top-e m occ) (list 'e "main" m occ))
;; Does the datum d have x in it?
(define (has-datum? d x)
  (or (equal? d x)
      (and (pair? d) (exists (lambda (y) (has-datum? y x)) d))))

;; let r = con I# (a) in r.
(define (box-int r a) (let-in r (con-ir i-hash-e a) (use r)))

;; tuples.vcore: binders, params, args, lets and cases of tuple rep,
;; (##), a con with a tuple field.
(define tuples-tops (lowered "tests/lower/tuples.vcore"))
(let* ([m "Tuples"]
       [check! (lambda (i occ rhs) (check-top! tuples-tops m i occ rhs))]
       [tt (lambda (occ) (top m occ #t))]
       [x0 (ix "x" 0)]
       [y1 (ix "y" 1)]
       [z (lambda (occ n) (var-l occ n 'zero #t))]
       [d (lambda (occ n) (var-l occ n 'double #t))])
  (check! 0 "qr"
          (fun (list x0 y1)
               (lv (list (ix "q" 3) (ix "r" 4))
                   (prim-ir "quotRemInt#" (list (u x0) (u y1)) 'can_fail)
                   (eval-in (ix "a" 5) (prim-ir "+#" (list (u (ix "q" 3)) (u (ix "r" 4)))
                                                'no_effect)
                            (box-int (lt "r" 6) (u (ix "a" 5)))))))
  (check! 1 "qrt"
          (fun (list x0 y1) (prim-ir "quotRemInt#" (list (u x0) (u y1)) 'can_fail)))
  ;; IO's return: x is not forced.
  (check! 2 "ret" (fun (list (lx "x" 0) (z "s" 1)) (vals (u (z "s" 1)) (u (lx "x" 0)))))
  ;; IO's bind: a let-values from an apply, a lifted and lazy.
  (check! 3 "bnd"
          (fun (list (lx "m" 0) (lx "k" 1) (z "s" 2))
               (lv (list (z "s" 4) (lx "x" 5))
                   (eval-in (lt "h" 6) (use (lx "m" 0))
                            (apply-ir (lt "h" 6) (u (z "s" 2))))
                   (eval-in (lt "h" 7) (use (lx "k" 1))
                            (apply-ir (lt "h" 7) (u (lx "x" 5)) (u (z "s" 4)))))))
  ;; A known call's lifted leaf, returned alone: forced.
  (check! 4 "kc"
          (fun (list (lx "x" 0) (z "s" 1))
               (lv (list (z "s" 3) (lx "x" 4))
                   (call (tt "ret") (u (lx "x" 0)) (u (z "s" 1)))
                   (tail-force (lx "x" 4) (lt "y" 5)))))
  ;; A tuple param is two params; b is an alias of the second.
  (check! 5 "tp" (fun (list (ix "t" 4) (lx "t" 5)) (tail-force (lx "t" 5) (lt "y" 6))))
  (check! 6 "pass" (fun (list (ix "t" 1) (lx "t" 2))
                        (call (tt "tp") (u (ix "t" 1)) (u (lx "t" 2)))))
  (check! 7 "inl" (fun (list x0 (lx "x" 1)) (call (tt "tp") (u x0) (u (lx "x" 1)))))
  (check! 8 "gx"
          (fun (list (lx "g" 0) (lx "x" 1))
               (lv (list (ix "a" 3) (lx "a" 4))
                   (eval-in (lt "h" 2) (use (lx "g" 0))
                            (apply-ir (lt "h" 2) (u (lx "x" 1))))
                   (call (tt "tp") (u (ix "a" 3)) (u (lx "a" 4))))))
  (check! 9 "unk"
          (fun (list (lx "f" 0) (ix "t" 2) (lx "t" 3))
               (eval-in (lt "h" 4) (use (lx "f" 0))
                        (apply-ir (lt "h" 4) (u (ix "t" 2)) (u (lx "t" 3))))))
  (check! 10 "unkn"
          (fun (list (lx "f" 0) (ix "n" 2) (z "n" 3) (d "n" 4))
               (eval-in (lt "h" 5) (use (lx "f" 0))
                        (apply-ir (lt "h" 5)
                                  (u (ix "n" 2)) (u (z "n" 3)) (u (d "n" 4))))))
  (check! 11 "tp2" (fun (list (ix "t" 2) (lx "t" 3) (lx "x" 1))
                        (tail-force (lx "x" 1) (lt "y" 4))))
  ;; A pap of the tuple's two atoms.
  (check! 12 "pp" (fun (list x0 (lx "x" 1))
                       (let-in (lt "p" 2) (pap-ir (tt "tp2") (u x0) (u (lx "x" 1)))
                               (use (lt "p" 2)))))
  ;; Over-applied: the call takes the tuple's atoms, the apply the rest.
  (check! 14 "ov"
          (fun (list x0 (lx "x" 1) (lx "x" 2))
               (eval-in (lt "r" 3) (call (tt "tpf") (u x0) (u (lx "x" 1)))
                        (apply-ir (lt "r" 3) (u (lx "x" 2))))))
  (check! 15 "nmk" (fun (list (ix "i" 0) (z "s" 1) (d "d" 2))
                        (vals (u (ix "i" 0)) (u (z "s" 1)) (u (d "d" 2)))))
  (check! 16 "nds" (fun (list (ix "n" 7) (z "n" 8) (d "n" 9))
                        (let-in (lt "r" 10) (con-ir (ghc-e "GHC.Internal.Types" "D#")
                                                    (u (d "n" 9)))
                                (use (lt "r" 10)))))
  ;; The case binder used whole: its three atoms.
  (check! 17 "nwh" (fun (list (ix "n" 4) (z "n" 5) (d "n" 6))
                        (call (tt "nds") (u (ix "n" 4)) (u (z "n" 5)) (u (d "n" 6)))))
  (check! 18 "one" (fun1 (lx "x" 0) (vals (u (lx "x" 0)))))
  (check! 19 "un1" (fun1 (lx "o" 3) (tail-force (lx "o" 3) (lt "y" 4))))
  (check! 20 "zz" (fun (list (z "s" 0) (z "s" 1)) (vals (u (z "s" 0)) (u (z "s" 1)))))
  (check! 21 "uarg" (fun1 (lx "f" 0) (eval-in (lt "h" 1) (use (lx "f" 0))
                                              (apply-ir (lt "h" 1) 'void))))
  (check! 22 "uret" (fun1 (lx "x" 0) '(atom void)))
  (check! 23 "ucase" (fun (list (z "u" 0) (lx "x" 1)) (tail-force (lx "x" 1) (lt "y" 3))))
  (check! 24 "lt1" (fun (list x0 (lx "x" 1)) (call (tt "tp") (u x0) (u (lx "x" 1)))))
  (check! 25 "lt2"
          (fun1 x0 (lv (list (ix "t" 5) (ix "t" 6))
                       (prim-ir "quotRemInt#" (list (u x0) '(lit (num int 3))) 'can_fail)
                       (box-int (lt "r" 7) (u (ix "t" 5))))))
  ;; A let-bound lambda returning a tuple: a known call, let-values.
  ;; The call is no tail: known_calls #t.
  (check! 26 "lb"
          (fun1 x0 (let-in (lt "f" 1)
                           (kfun (list (ix "y" 2)) (vals (u (ix "y" 2)) (u (ix "y" 2))))
                           (lv (list (ix "a" 4) (ix "b" 5)) (call (lt "f" 1) (u x0))
                               (box-int (lt "r" 6) (u (ix "a" 4)))))))
  ;; An under-applied unboxed worker: an eta fun, known by g's TYPE.
  (check! 27 "ue"
          (fun (list x0 y1)
               (let-in (lt "g" 2)
                       (kfun (list (ix "eta" 6)) (vals (u x0) (u (ix "eta" 6))))
                       (lv (list (ix "a" 4) (ix "b" 5)) (call (lt "g" 2) (u y1))
                           (box-int (lt "r" 7) (u (ix "b" 5)))))))
  ;; A strict tuple field: its lifted leaf is not forced, nor evaluated.
  (check! 28 "mkp" (fun (list x0 (lx "x" 1))
                        (let-in (lt "r" 2) (con-ir (top-e m "P") (u x0) (u (lx "x" 1)))
                                (use (lt "r" 2)))))
  (check! 29 "getp"
          (fun1 (lx "p" 0)
                (eval-in (lt "w" 1) (use (lx "p" 0))
                         (list 'case (u (lt "w" 1))
                               (list (list 'alt (list 'acon (top-e m "P"))
                                           (list (ix "t" 6) (lx "t" 7))
                                           (tail-force (lx "t" 7) (lt "y" 8)))))))))

;; The atoms of the apply in the top datum t, a fun whose body is
;; eval h = f in apply h atoms.
(define (apply-atoms t)
  (let* ([fun (list-ref t 2)]
         [body (list-ref fun 2)]
         [app (list-ref body 3)])
    (list-ref app 2)))

;; An apply's atom count is the width of the callee's param type: 2
;; for (# Int#, Int #), 3 for (# Int#, (# State#, Double# #) #).
(for-each
 (lambda (i n)
   (check-equal! (string-append "apply width " (number->string n))
                 n (length (apply-atoms (list-ref tuples-tops i)))))
 '(9 10) '(2 3))

;;; Unboxed sums (Note [Unboxed sums])

(define (wv occ n) (var-l occ n 'word #t))
(define (wlit k) (list 'lit (list 'num 'word k)))
(define (tag-alt k rhs) (list 'alt (list 'alit (list 'num 'word k)) '() rhs))
(define (default-alt rhs) (list 'alt 'default '() rhs))
(define (case-ir a alts) (list 'case a alts))
;; eval c = (atom a) in body: a cast.
(define (cast-in c a body) (eval-in c (list 'atom a) body))
;; A pointer slot's dummy: void cast to the slot's rep (D214).
(define (dummy-in c body) (cast-in c 'void body))

;; sums.vcore: construction (tag, casts, dummies), cases on the tag,
;; sum params, args, lets and REPARGs.
(define sums-tops (lowered "tests/lower/sums.vcore"))
(let* ([m "Sums"]
       [check! (lambda (i occ rhs) (check-top! sums-tops m i occ rhs))]
       [tt (lambda (occ) (top m occ #t))]
       [x0 (lx "x" 0)]
       [ul (lambda (occ n) (var-l occ n 'unlifted #t))]
       [i0 (lambda (r) (box-int r '(lit (num int 0))))]
       [s1 (lambda (n) (list (wv "s" n) (lx "s" (+ n 1)) (ul "s" (+ n 2))))]
       [ud (lambda (n) (ul "dummy" n))]
       [ld (lambda (n) (lt "dummy" n))])
  (check! 0 "mk1a" (fun1 x0 (dummy-in (ud 1) (vals (wlit 1) (u x0) (u (ud 1))))))
  (check! 1 "mk1b"
          (fun1 (ul "b" 0) (dummy-in (ld 1) (vals (wlit 2) (u (ld 1)) (u (ul "b" 0))))))
  ;; No default: the first alt becomes it.
  (check! 2 "cs1"
          (fun (s1 4)
               (case-ir (u (wv "s" 4))
                        (list (default-alt (tail-force (lx "s" 5) (lt "y" 7)))
                              (tag-alt 2 (i0 (lt "r" 8)))))))
  (check! 3 "mk2"
          (fun1 (var-l "w" 0 'word8 #t)
                (cast-in (wv "cast" 1) (u (var-l "w" 0 'word8 #t))
                         (vals (wlit 2) (u (wv "cast" 1))))))
  (check! 4 "lit2"
          (fun1 x0 (cast-in (wv "cast" 1) '(lit (num int 7))
                            (vals (wlit 1) (u (wv "cast" 1))))))
  (check! 5 "cs2"
          (fun (list (wv "s" 3) (wv "s" 4))
               (case-ir (u (wv "s" 3))
                        (list (default-alt '(atom (lit (num int 0))))
                              (tag-alt 1 (cast-in (ix "i" 5) (u (wv "s" 4))
                                                  (use (ix "i" 5))))))))
  ;; A lone acon: no tag test.
  (check! 6 "lone"
          (fun (list (wv "s" 3) (wv "s" 4))
               (cast-in (var-l "a" 5 'addr #t) (u (wv "s" 4))
                        (use (var-l "a" 5 'addr #t)))))
  ;; x is widened into the word64 slot, y takes the word slot.
  (check! 7 "mk3"
          (fun (list (ix "x" 0) (ix "y" 1))
               (cast-in (var-l "cast" 2 'word64 #t) (u (ix "x" 0))
                        (cast-in (wv "cast" 3) (u (ix "y" 1))
                                 (vals (wlit 1) (u (var-l "cast" 2 'word64 #t))
                                       (u (wv "cast" 3)))))))
  (check! 8 "mk3b"
          (fun1 (var-l "n" 0 'int64 #t)
                (cast-in (var-l "cast" 1 'word64 #t) (u (var-l "n" 0 'int64 #t))
                         (vals (wlit 2) (u (var-l "cast" 1 'word64 #t)) (wlit 0)))))
  ;; A tuple field: two casts, then the tuple case has no node.
  (check! 9 "cs3"
          (let ([w64 (var-l "s" 8 'word64 #t)])
            (fun (list (wv "s" 7) w64 (wv "s" 9))
                 (case-ir (u (wv "s" 7))
                          (list (default-alt
                                 (cast-in (ix "t" 10) (u w64)
                                          (cast-in (ix "t" 11) (u (wv "s" 9))
                                                   (prim-ir "+#" (list (u (ix "t" 10))
                                                                       (u (ix "t" 11)))
                                                            'no_effect))))
                                (let ([n12 (var-l "n" 12 'int64 #t)])
                                  (tag-alt 2 (cast-in n12 (u w64)
                                                      (prim-ir "int64ToInt#"
                                                               (list (u n12))
                                                               'no_effect)))))))))
  (check! 10 "mk4"
          (fun1 (var-l "f" 0 'float #t)
                (vals (wlit 1) '(lit (num word64 0)) (u (var-l "f" 0 'float #t))
                      '(lit (num double 0)))))
  (check! 11 "cs4"
          (let ([d6 (var-l "s" 6 'double #t)])
            (fun (list (wv "s" 3) (var-l "s" 4 'word64 #t) (var-l "s" 5 'float #t) d6)
                 (case-ir (u (wv "s" 3))
                          (list (default-alt '(atom (lit (num double 0))))
                                (tag-alt 2 (use d6)))))))
  (check! 12 "pass" (fun (s1 1) (apply call (tt "cs1") (map u (s1 1)))))
  (check! 13 "arg"
          (fun1 x0 (dummy-in (ud 1) (call (tt "cs1") (wlit 1) (u x0) (u (ud 1))))))
  ;; A sum from an apply: a let-values, the lifted slot lazy.
  (check! 14 "call"
          (fun (list (lx "g" 0) (lx "x" 1))
               (lv (list (wv "w" 6) (lx "w" 7) (ul "w" 8))
                   (eval-in (lt "h" 5) (use (lx "g" 0))
                            (apply-ir (lt "h" 5) (u (lx "x" 1))))
                   (case-ir (u (wv "w" 6))
                            (list (default-alt (tail-force (lx "w" 7) (lt "y" 9)))
                                  (tag-alt 2 (i0 (lt "r" 10))))))))
  ;; The case binder used whole: its three atoms.
  (check! 15 "whole"
          (fun (s1 3)
               (case-ir (u (wv "s" 3))
                        (list (default-alt (apply call (tt "cs1") (map u (s1 3))))
                              (tag-alt 2 (i0 (lt "r" 6)))))))
  (check! 16 "lets"
          (fun1 x0 (dummy-in (ud 2) (call (tt "cs1") (wlit 1) (u x0) (u (ud 2))))))
  (check-equal! "Sums: bare"
                (list 'top (top m "bare" #f)
                      (thunk (let-in (lt "f" 2)
                                     (fun1 (lx "eta" 0)
                                           (dummy-in (ud 1)
                                                     (vals (wlit 1) (u (lx "eta" 0))
                                                           (u (ud 1)))))
                                     (use (lt "f" 2)))))
                (list-ref sums-tops 17))
  ;; A zero field has no slot; the lifted slot gets a dummy.
  (check! 18 "mk5" (fun1 x0 (dummy-in (ld 1) (vals (wlit 1) (u (ld 1))))))
  (check! 19 "cs5"
          (fun (list (lx "f" 0) (wv "s" 5) (lx "s" 6))
               (case-ir (u (wv "s" 5))
                        (list (default-alt (eval-in (lt "h" 7) (use (lx "f" 0))
                                                    (apply-ir (lt "h" 7) 'void)))
                              (tag-alt 2 (tail-force (lx "s" 6) (lt "y" 8)))))))
  ;; A strict sum REPARG: its lifted slot is not forced, nor evaluated.
  (check! 20 "mkq" (fun1 x0 (let-in (lt "r" 1) (con-ir (top-e m "Q") (wlit 2) (u x0))
                                    (use (lt "r" 1)))))
  (let ([tag-case (case-ir (u (wv "m" 6))
                           (list (default-alt (i0 (lt "r" 8)))
                                 (tag-alt 2 (tail-force (lx "m" 7) (lt "y" 9)))))])
    (check! 21 "getq"
            (fun1 (lx "q" 0)
                  (eval-in (lt "w" 1) (use (lx "q" 0))
                           (case-ir (u (lt "w" 1))
                                    (list (list 'alt (list 'acon (top-e m "Q"))
                                                (list (wv "m" 6) (lx "m" 7))
                                                tag-case)))))))
  (check! 22 "unks"
          (fun (cons (lx "f" 0) (s1 2))
               (eval-in (lt "h" 5) (use (lx "f" 0))
                        (apply apply-ir (lt "h" 5) (map u (s1 2))))))
  ;; A sum in a sum: the inner sum's slots are in the outer's.
  (check! 23 "nest"
          (fun1 x0 (dummy-in (ud 1) (vals (wlit 1) (u x0) (u (ud 1)) (wlit 1)
                                          '(lit (num double 0))))))
  (check! 24 "nestd"
          (fun1 (var-l "d" 0 'double #t)
                (dummy-in (ld 1)
                          (dummy-in (ud 2)
                                    (vals (wlit 2) (u (ld 1)) (u (ud 2)) (wlit 0)
                                          (u (var-l "d" 0 'double #t)))))))
  ;; The inner case is on the inner tag, the outer's fourth slot.
  (let ([inner (case-ir (u (wv "s" 10))
                        (list (default-alt (tail-force (lx "s" 8) (lt "y" 12)))
                              (tag-alt 2 (i0 (lt "r" 13)))))])
    (check! 25 "cn"
            (fun (list (wv "s" 7) (lx "s" 8) (ul "s" 9) (wv "s" 10)
                       (var-l "s" 11 'double #t))
                 (case-ir (u (wv "s" 7))
                          (list (default-alt inner)
                                (tag-alt 2 (box-int (lt "r" 14) '(lit (num int 1)))))))))
  ;; A lone acon on a worker app: the cast in, the cast out, no tag test.
  (check! 26 "known"
          (fun1 (ix "x" 0)
                (cast-in (wv "cast" 3) (u (ix "x" 0))
                         (cast-in (ix "y" 4) (u (wv "cast" 3)) (use (ix "y" 4))))))
  (check! 27 "tup"
          (fun1 x0 (dummy-in (ud 1)
                             (vals '(lit (num int 3)) (wlit 1) (u x0) (u (ud 1))))))
  ;; Default and two acons: the default stays first.
  (check! 28 "three"
          (fun (list (wv "s" 4) (wv "s" 5))
               (case-ir (u (wv "s" 4))
                        (list (default-alt '(atom (lit (num int 0))))
                              (tag-alt 1 (cast-in (ix "i" 6) (u (wv "s" 5))
                                                  (use (ix "i" 6))))
                              (tag-alt 3 (cast-in (var-l "a" 7 'addr #t) (u (wv "s" 5))
                                                  '(atom (lit (num int 1)))))))))
  ;; EmptyCase: on the tag for a sum, on void for a tuple.
  (check! 29 "emps" (fun (s1 2) (case-ir (u (wv "s" 2)) '())))
  (check! 30 "empt" (fun (list (ix "t" 2) (ix "t" 3)) (case-ir 'void '()))))

;; An apply's atom count is the width of the callee's param type: 3
;; for (# Int | ByteArray# #), the tag and two slots.
(check-equal! "apply width of a sum" 3 (length (apply-atoms (list-ref sums-tops 22))))

;;; Join points (Note [Join points] in (vhc backend join-points))

;; joins.vcore: fun joins (failure branches, nested, in an eval rhs,
;; after seq, through an alias, tuple params and results), joinrecs,
;; nullary joins (a thunk, Int#), what stays (a call or can_fail rhs,
;; a forced or captured thunk, a pap), and known_calls.
(define joins-tops (lowered "tests/lower/joins.vcore"))
(let* ([m "Joins"]
       [check! (lambda (i occ rhs) (check-top! joins-tops m i occ rhs))]
       [b0 (lx "b" 0)]
       [x0 (lx "x" 0)]
       [x1 (lx "x" 1)]
       [inc (top m "inc" #t)]
       [ty-con (lambda (occ . as) (list 'con (ghc-e "GHC.Internal.Types" occ) as))]
       [b-alt (lambda (occ rhs)
                (list 'alt (list 'acon (ghc-e "GHC.Internal.Types" occ)) '() rhs))]
       ;; eval w = (atom b) in case w of { False -> f; True -> t }
       [if-b (lambda (b w f t)
               (eval-in w (use b)
                        (case-ir (u w) (list (b-alt "False" f) (b-alt "True" t)))))]
       [i-box (lambda (r n) (let-in r (ty-con "I#" (lit n)) (use r)))]
       [d-alt (lambda (rhs) (list 'alt 'default '() rhs))]
       [zero-ds (lambda (n) (var-l "ds" n 'zero #t))]
       [c1 (lx "c" 1)]
       [fail2 (lt "fail" 2)]
       [f1 (lt "f" 1)]
       [k2 (lt "k" 2)]
       [k3 (lt "k" 3)]
       [n1 (ix "n" 1)]
       [plus (lambda (a b) (prim-ir "+#" (list a b) 'no_effect))])
  ;; fail (##) in two alts: a join, jumps with void.
  (check! 3 "shared"
          (fun (list b0 c1)
               (join-in fail2 (list (zero-ds 3)) (i-box (lt "r" 6) 0)
                        (if-b b0 (lt "w" 4) (jump fail2 'void)
                              (if-b c1 (lt "w" 5) (jump fail2 'void)
                                    (i-box (lt "r" 7) 1))))))
  ;; The outer fail is called from the inner fail's rhs: both are
  ;; joins (bottom-up), the outer jump sits in the inner join's rhs.
  (check! 4 "nested"
          (fun (list b0 c1)
               (join-in fail2 (list (zero-ds 3)) (i-box (lt "r" 9) 0)
                        (if-b b0 (lt "w" 4) (jump fail2 'void)
                              (join-in (lt "fail" 5) (list (zero-ds 6))
                                       (if-b c1 (lt "w" 7) (jump fail2 'void)
                                             (i-box (lt "r" 10) 1))
                                       (if-b c1 (lt "w" 8) (jump (lt "fail" 5) 'void)
                                             (i-box (lt "r" 11) 2)))))))
  (check! 5 "loop"
          (fun (list x0)
               (joinrec-in (list (jbind (lt "go" 1) (list (lx "n" 2))
                                        (if-b (lx "n" 2) (lt "w" 3)
                                              (let-in (lt "a" 4) (ty-con "True")
                                                      (jump (lt "go" 1) (u (lt "a" 4))))
                                              (use (lt "w" 3)))))
                           (jump (lt "go" 1) (u x0)))))
  (check! 6 "evenOdd"
          (fun (list x0)
               (joinrec-in
                (list (jbind (lt "ev" 1) (list (lx "n" 2))
                             (if-b (lx "n" 2) (lt "w" 3)
                                   (let-in (lt "r" 7) (ty-con "True") (use (lt "r" 7)))
                                   (let-in (lt "a" 8) (ty-con "False")
                                           (jump (lt "od" 4) (u (lt "a" 8))))))
                      (jbind (lt "od" 4) (list (lx "m" 5))
                             (if-b (lx "m" 5) (lt "w" 6)
                                   (let-in (lt "r" 9) (ty-con "False") (use (lt "r" 9)))
                                   (let-in (lt "a" 10) (ty-con "False")
                                           (jump (lt "ev" 1) (u (lt "a" 10)))))))
                (jump (lt "ev" 1) (u x0)))))
  ;; e escapes: no joinrec. f's uses are calls: #t; e: #f.
  (check! 7 "mixed"
          (fun (list x0)
               (list 'letrec
                     (list (list 'bind f1
                                 (kfun (list (lx "y" 2)) (call f1 (u (lx "y" 2)))))
                           (list 'bind (lt "e" 3)
                                 (fun (list (lx "z" 4)) (call f1 (u (lx "z" 4))))))
                     (use (lt "e" 3)))))
  ;; A thunk forced only in tail: a nullary join, no thunk.
  (check! 8 "lazyRet"
          (fun (list b0 x1)
               (join-in (lx "y" 2) '() (call inc (u x1))
                        (if-b b0 (lt "w" 3) (jump (lx "y" 2)) (jump (lx "y" 2))))))
  (check! 9 "intHash"
          (fun (list b0 n1)
               (join-in (ix "y" 2) '() (plus (u n1) (lit 2))
                        (if-b b0 (lt "w" 3) (jump (ix "y" 2)) (list 'atom (lit 0))))))
  (check! 10 "intHash2"
          (fun (list b0 n1)
               (join-in (ix "y" 2) '()
                        (eval-in (ix "a" 4) (plus (u n1) (lit 1))
                                 (plus (u (ix "a" 4)) (lit 2)))
                        (if-b b0 (lt "w" 3) (jump (ix "y" 2)) (list 'atom (lit 0))))))
  ;; Not ok for speculation: the eval stays.
  (check! 11 "callLet"
          (fun (list b0 x1)
               (eval-in (ix "y" 2) (call (top m "mk" #t) (u x1))
                        (if-b b0 (lt "w" 3) (use (ix "y" 2)) (list 'atom (lit 0))))))
  (check! 12 "quot3"
          (fun (list b0 (ix "y" 1))
               (eval-in (ix "x" 2)
                        (prim-ir "quotInt#" (list (u (ix "y" 1)) (lit 3)) 'can_fail)
                        (if-b b0 (lt "w" 3) (use (ix "x" 2)) (list 'atom (lit 0))))))
  ;; Thunks that stay: forced in a scrutinee, an arg in one alt.
  (check! 13 "scrutThunk"
          (fun (list x0)
               (let-in (lx "y" 1) (thunk (call inc (u x0)))
                       (eval-in (lt "w" 2) (use (lx "y" 1))
                                (case-ir (u (lt "w" 2))
                                         (list (d-alt (call inc (u (lt "w" 2))))))))))
  (check! 14 "mixedUse"
          (fun (list b0 x1)
               (let-in (lx "y" 2) (thunk (call inc (u x1)))
                       (if-b b0 (lt "w" 3) (tail-force (lx "y" 2) (lt "y" 4))
                             (call inc (u (lx "y" 2)))))))
  ;; y is captured by z's rhs: a thunk; z is only returned: a join.
  (check! 15 "captured"
          (fun (list x0)
               (let-in (lx "y" 1) (thunk (call inc (u x0)))
                       (join-in (lx "z" 2) '() (call inc (u (lx "y" 1)))
                                (jump (lx "z" 2))))))
  ;; Only calls, not all in tail: known_calls #t.
  (check! 16 "inThunk"
          (fun (list x0)
               (let-in f1 (kfun (list (lx "y" 2)) (tail-force (lx "y" 2) (lt "y" 3)))
                       (let-in (lx "a" 4) (thunk (call (lt "f" 1) (u x0)))
                               (call inc (u (lx "a" 4)))))))
  (check! 17 "inScrut"
          (fun (list x0)
               (let-in f1 (kfun (list (lx "y" 2)) (tail-force (lx "y" 2) (lt "y" 4)))
                       (eval-in (lt "w" 3) (call (lt "f" 1) (u x0))
                                (case-ir (u (lt "w" 3))
                                         (list (d-alt (call inc (u (lt "w" 3))))))))))
  (check! 18 "overApp"
          (fun (list x0)
               (let-in (lt "f" 1) (kfun (list (lx "y" 2)) (use inc))
                       (eval-in (lt "r" 3) (call (lt "f" 1) (u x0))
                                (apply-ir (lt "r" 3) (u x0))))))
  (check! 19 "someTail"
          (fun (list x0)
               (let-in f1 (kfun (list (lx "y" 2)) (tail-force (lx "y" 2) (lt "y" 4)))
                       (eval-in (lt "w" 3) (call (lt "f" 1) (u x0))
                                (case-ir (u (lt "w" 3))
                                         (list (d-alt (call f1 (u (lt "w" 3))))))))))
  ;; Dead: no use, vacuously #t.
  (check! 20 "dead"
          (fun (list x0)
               (let-in f1 (kfun (list (lx "y" 2)) (tail-force (lx "y" 2) (lt "y" 3)))
                       (tail-force x0 (lt "y" 4)))))
  ;; A pap, an arg: #f.
  (check! 21 "papRet"
          (fun (list x0)
               (let-in (lt "f" 1)
                       (fun (list (lx "y" 2) (lx "z" 3))
                            (tail-force (lx "y" 2) (lt "y" 4)))
                       (let-in (lt "p" 5) (pap-ir (lt "f" 1) (u x0)) (use (lt "p" 5))))))
  (check! 22 "asArg"
          (fun (list x0)
               (let-in f1 (fun (list (lx "y" 2)) (tail-force (lx "y" 2) (lt "y" 3)))
                       (call (top m "ap" #t) (u (lt "f" 1)) (u x0)))))
  ;; A join inside an eval rhs: its jumps are tails of the rhs.
  (check! 23 "inEval"
          (fun (list b0 x1 (lx "y" 2))
               (eval-in (lt "w" 6)
                        (join-in k3 (list (lx "m" 4)) (tail-force (lx "m" 4) (lt "y" 7))
                                 (if-b b0 (lt "w" 5) (jump k3 (u x1))
                                       (jump k3 (u (lx "y" 2)))))
                        (case-ir (u (lt "w" 6))
                                 (list (d-alt (call inc (u (lt "w" 6)))))))))
  ;; seq a (k x): the call is an IR tail.
  (check! 24 "seqJoin"
          (fun (list (lx "a" 0) x1)
               (join-in (lt "k" 2) (list (lx "m" 3)) (tail-force (lx "m" 3) (lt "y" 4))
                        (eval-in (lt "a" 5) (use (lx "a" 0)) (jump (lt "k" 2) (u x1))))))
  ;; g = k is an alias: the calls name k.
  (check! 25 "alias"
          (fun (list b0 x1 (lx "y" 2))
               (join-in (lt "k" 3) (list (lx "m" 4)) (tail-force (lx "m" 4) (lt "y" 7))
                        (if-b b0 (lt "w" 6) (jump (lt "k" 3) (u x1))
                              (jump (lt "k" 3) (u (lx "y" 2)))))))
  ;; A tuple param: two join params, two jump args.
  (check! 26 "tupParam"
          (fun (list b0 x1)
               (join-in k2 (list (ix "t" 8) (lx "t" 9))
                        (tail-force (lx "t" 9) (lt "y" 10))
                        (if-b b0 (lt "w" 7) (jump k2 (lit 1) (u x1))
                              (jump k2 (lit 2) (u x1))))))
  (check! 27 "tupRet"
          (fun (list b0 x1)
               (join-in k2 (list (lx "m" 3)) (vals (lit 1) (u (lx "m" 3)))
                        (if-b b0 (lt "w" 4) (jump k2 (u x1)) (jump k2 (u x1))))))
  ;; k m = \n -> m, called k x: lowering's arity is 2, so a pap. No
  ;; join and known_calls #f: a join whose rhs has more lambdas than
  ;; its jumps' args is not found.
  (check! 28 "lamRet"
          (fun (list b0 x1)
               (let-in (lt "k" 2)
                       (fun (list (lx "m" 3) (lx "n" 4))
                            (tail-force (lx "m" 3) (lt "y" 6)))
                       (if-b b0 (lt "w" 5)
                             (let-in (lt "p" 7) (pap-ir k2 (u x1)) (use (lt "p" 7)))
                             (let-in (lt "p" 8) (pap-ir k2 (u x1)) (use (lt "p" 8)))))))
  ;; Tops never get known_calls, exported or not.
  (check! 29 "expF" (fun (list x0) (tail-force x0 (lt "y" 1))))
  (check! 30 "locF" (fun (list x0) (tail-force x0 (lt "y" 1))))
  (check-equal! "Joins: 32 tops" 32 (length joins-tops)))

;; Golden fixtures, binding by binding (lower-each).
(let* ([reps (lower-each (read-ok "tests/core/golden/main/Reps.vcore"))]
       [tt (lambda (occ) (top "Reps" occ #t))]
       [z (lambda (occ n) (var-l occ n 'zero #t))])
  (check-equal! "Reps: readMV"
                (list 'top (tt "readMV")
                      (fun (list (var-l "v" 4 'unlifted #t) (z "s" 5))
                           (lv (list (z "ds" 10) (lx "ds" 11))
                               (list 'prim '(primop "readMutVar#")
                                     (list (u (var-l "v" 4 'unlifted #t)) (u (z "s" 5)))
                                     'read_write_effect #f)
                               (vals (u (z "ds" 10)) (u (lx "ds" 11))))))
                (lookup-occ "readMV" reps))
  (check-equal! "Reps: zeros"
                (list 'top (tt "zeros")
                      (fun (list (z "ds" 0) (z "ds" 1) (z "ds" 2))
                           (box-int (lt "r" 3) '(lit (num int 0)))))
                (lookup-occ "zeros" reps))
  (check-equal! "Reps: nested"
                (list 'top (tt "nested")
                      (fun (list (ix "ds" 7) (z "ds" 8) (var-l "ds" 9 'double #t))
                           (eval-in (ix "a" 11)
                                    (eval-in (ix "a" 10)
                                             (prim-ir "double2Int#"
                                                      (list (u (var-l "ds" 9 'double #t)))
                                                      'no_effect)
                                             (prim-ir "+#" (list (u (ix "ds" 7))
                                                                 (u (ix "a" 10)))
                                                      'no_effect))
                                    (box-int (lt "r" 12) (u (ix "a" 11))))))
                (lookup-occ "nested" reps))
  (check-equal! "Reps: one"
                (list 'top (tt "one")
                      (fun1 (ix "ds" 3) (box-int (lt "r" 4) (u (ix "ds" 3)))))
                (lookup-occ "one" reps))
  ;; (sum word lifted word double): the first alt becomes the default.
  ;; The alts are lowered in Core's order, so their serials go up.
  (let* ([s7 (wv "s" 7)]
         [s8 (var-l "s" 8 'double #t)]
         [w12 (var-l "w" 12 'word8 #t)]
         [no-eff (lambda (op as) (prim-ir op as 'no_effect))]
         [alt2 (eval-in (ix "a" 10) (no-eff "double2Int#" (list (u s8)))
                        (box-int (lt "r" 11) (u (ix "a" 10))))]
         [w2i (eval-in (wv "a" 13) (no-eff "word8ToWord#" (list (u w12)))
                       (no-eff "word2Int#" (list (u (wv "a" 13)))))]
         [alt3 (cast-in w12 (u s7)
                        (eval-in (ix "a" 14) w2i (box-int (lt "r" 15) (u (ix "a" 14)))))])
    (check-equal! "Reps: sumA"
                  (list 'top (tt "sumA")
                        (fun (list (wv "s" 5) (lx "s" 6) s7 s8)
                             (case-ir (u (wv "s" 5))
                                      (list (default-alt
                                             (tail-force (lx "s" 6) (lt "y" 9)))
                                            (tag-alt 2 alt2)
                                            (tag-alt 3 alt3)))))
                  (lookup-occ "sumA" reps)))
  ;; (sum word unlifted word64 float): the Int# of the tuple alt is in
  ;; the word64 slot, the Unit# alt has no field.
  (let* ([s10 (var-l "s" 10 'unlifted #t)]
         [s11 (var-l "s" 11 'word64 #t)]
         [s12 (var-l "s" 12 'float #t)]
         [n19 (var-l "n" 19 'int64 #t)]
         [no-eff (lambda (op as) (prim-ir op as 'no_effect))]
         [sum1 (eval-in (ix "a" 14) (no-eff "sizeofByteArray#" (list (u s10)))
                        (no-eff "+#" (list (u (ix "ds" 13)) (u (ix "a" 14)))))]
         [alt1 (cast-in (ix "ds" 13) (u s11)
                        (eval-in (ix "a" 15) sum1 (box-int (lt "r" 16) (u (ix "a" 15)))))]
         [alt2 (eval-in (ix "a" 17) (no-eff "float2Int#" (list (u s12)))
                        (box-int (lt "r" 18) (u (ix "a" 17))))]
         [alt3 (cast-in n19 (u s11)
                        (eval-in (ix "a" 20) (no-eff "int64ToInt#" (list (u n19)))
                                 (box-int (lt "r" 21) (u (ix "a" 20)))))])
    (check-equal! "Reps: sumB"
                  (list 'top (tt "sumB")
                        (fun (list (wv "s" 9) s10 s11 s12)
                             (case-ir (u (wv "s" 9))
                                      (list (default-alt alt1)
                                            (tag-alt 2 alt2)
                                            (tag-alt 3 alt3)
                                            (tag-alt 4 (box-int (lt "r" 22)
                                                                '(lit (num int 0))))))))
                  (lookup-occ "sumB" reps))))

;; The SumRep port against GHC: in the goldens, each binder and
;; REPARG of a rep with a sum in it has that rep as its TYPE's rep
;; (type-rep). The plugin gave the rep.
(define (has-sum? rep)
  (match rep
    [(core:tuple reps) (exists has-sum? reps)]
    [(core:sum _) #t]
    [else #f]))

;; The binders of e: lam, let, case and alt binders.
(define (expr-bndrs e)
  (match e
    [(core:app fn args) (apply append (expr-bndrs fn) (map expr-bndrs args))]
    [(core:lam bs body) (append bs (expr-bndrs body))]
    [(core:let b body) (append (bind-bndrs b) (expr-bndrs body))]
    [(core:case scrut b _ alts)
     (append (expr-bndrs scrut) (list b)
             (apply append (map (lambda (a) (append (core:alt-bndrs a)
                                                    (expr-bndrs (core:alt-rhs a))))
                                alts)))]
    [(core:cast inner _) (expr-bndrs inner)]
    [else '()]))

(define (bind-bndrs b)
  (match b
    [(core:nonrec x rhs) (cons x (expr-bndrs rhs))]
    [(core:rec defs)
     (apply append
            (map (lambda (d) (cons (core:def-bndr d) (expr-bndrs (core:def-rhs d))))
                 defs))]))

(for-each
 (lambda (f)
   (let* ([v (read-ok (string-append "tests/core/golden/main/" f ".vcore"))]
          [env (lower-env-with-stubs v)]
          [ids (filter (lambda (b) (and (core:id? b) (has-sum? (core:id-rep b))))
                       (apply append (map bind-bndrs (cf:vcore-binds v))))]
          [repargs (filter (lambda (r) (has-sum? (core:reparg-rep r)))
                           (apply append
                                  (map (lambda (d)
                                         (match d
                                           [(core:data _ _ _ cs)
                                            (apply append (map core:con-repargs cs))]
                                           [else '()]))
                                       (cf:vcore-decls v))))]
          [pairs (append (map (lambda (b) (cons (core:id-type b) (core:id-rep b))) ids)
                         (map (lambda (r) (cons (core:reparg-type r) (core:reparg-rep r)))
                              repargs))])
     (check! (string-append f ": has sum reps") (pair? pairs))
     (for-each (lambda (p)
                 (check-equal! (format "~a: SumRep of ~s" f (ir->datum (cdr p)))
                               (ir->datum (cdr p))
                               (ir->datum (type-rep env '() (car p)))))
               pairs)))
 '("Reps" "Ext" "Decls"))

;; Ext sumInc and the MaybeU of Decls (an UNPACKed !(Maybe Int): a
;; sum REPARG (sum word lifted)).
(let* ([ext (lower-each (read-ok "tests/core/golden/main/Ext.vcore"))]
       [decls (lower-each (read-ok "tests/core/golden/main/Decls.vcore"))]
       [maybe-alt (lambda (occ bs rhs)
                    (list 'alt (list 'acon (ghc-e "GHC.Internal.Maybe" occ)) bs rhs))]
       [i0 (lambda (r) (box-int r '(lit (num int 0))))])
  (let* ([unit-alt (list 'alt (list 'acon (ghc-e "GHC.Internal.Tuple" "()")) '()
                         (i0 (lt "r" 11)))]
         [inc (eval-in (ix "a" 9)
                       (prim-ir "+#" (list (u (ix "n" 8)) '(lit (num int 1))) 'no_effect)
                       (box-int (lt "r" 10) (u (ix "a" 9))))]
         [alt2 (eval-in (lt "wild" 4) (use (lx "s" 6))
                        (case-ir (u (lt "wild" 4)) (list unit-alt)))])
    (check-equal! "Ext: sumInc"
                  (list 'top (top "Ext" "sumInc" #t)
                        (fun (list (wv "s" 5) (lx "s" 6) (wv "s" 7))
                             (case-ir (u (wv "s" 5))
                                      (list (default-alt
                                             (cast-in (ix "n" 8) (u (wv "s" 7)) inc))
                                            (tag-alt 2 alt2)))))
                  (lookup-occ "sumInc" ext)))
  ;; The wrapper: a let-values of the case that builds the sum, then
  ;; the con. The lifted slot is not forced, though the field is strict.
  (let* ([build (case-ir (u (lt "conrep" 5))
                         (list (maybe-alt "Nothing" '()
                                          (dummy-in (lt "dummy" 8)
                                                    (vals (wlit 1) (u (lt "dummy" 8)))))
                               (maybe-alt "Just" (list (lx "unbx" 6))
                                          (vals (wlit 2) (u (lx "unbx" 6))))))]
         [con (let-in (lt "r" 11)
                      (con-ir (top-e "Decls" "MaybeU")
                              (u (wv "unbx" 9)) (u (lx "unbx" 10)))
                      (use (lt "r" 11)))])
    (check-equal! "Decls: $WMaybeU"
                  (list 'top (top "Decls" "$WMaybeU" #t)
                        (fun1 (lx "conrep" 4)
                              (lv (list (wv "unbx" 9) (lx "unbx" 10))
                                  (eval-in (lt "conrep" 5) (use (lx "conrep" 4)) build)
                                  con)))
                  (lookup-occ "$WMaybeU" decls)))
  (check-equal! "Decls: mkMaybeU"
                (list 'top (top "Decls" "mkMaybeU" #t)
                      (fun1 (lx "ds" 0)
                            (call (top "Decls" "$WMaybeU" #t) (u (lx "ds" 0)))))
                (lookup-occ "mkMaybeU" decls))
  ;; The field's two atoms, then a case on the tag.
  (let* ([maybe-con (lambda (r occ . as)
                      (let-in r (apply con-ir (ghc-e "GHC.Internal.Maybe" occ) as)
                              (use r)))]
         [tag-case (case-ir (u (wv "bx" 9))
                            (list (default-alt (maybe-con (lt "r" 11) "Nothing"))
                                  (tag-alt 2 (maybe-con (lt "r" 12) "Just"
                                                        (u (lx "bx" 10))))))]
         [outer (case-ir (u (lt "wild" 7))
                         (list (maybe-alt "Nothing" '() (i0 (lt "r" 13)))
                               (maybe-alt "Just" (list (lx "n" 8))
                                          (tail-force (lx "n" 8) (lt "y" 14)))))]
         [alt (list 'alt (list 'acon (top-e "Decls" "MaybeU"))
                    (list (wv "bx" 9) (lx "bx" 10))
                    (eval-in (lt "wild" 7) tag-case outer))])
    (check-equal! "Decls: maybeU"
                  (list 'top (top "Decls" "maybeU" #t)
                        (fun1 (lx "ds" 0)
                              (eval-in (lt "wild" 1) (use (lx "ds" 0))
                                       (case-ir (u (lt "wild" 1)) (list alt)))))
                  (lookup-occ "maybeU" decls))))

;; The labels of the joins and jbinds in the datum d, in order.
(define (join-labels d)
  (cond
    [(not (pair? d)) '()]
    [(memq (car d) '(join jbind))
     (cons (cadr d) (apply append (map join-labels (cddr d))))]
    [else (apply append (map join-labels d))]))

;; The join of label l in d, or #f.
(define (find-join l d)
  (cond
    [(not (pair? d)) #f]
    [(and (eq? (car d) 'join) (equal? (cadr d) l)) d]
    [else (exists (lambda (x) (find-join l x)) d)]))

;; Does d have a call of a local fn?
(define (has-local-call? d)
  (cond
    [(not (pair? d)) #f]
    [(and (eq? (car d) 'call) (pair? (cdr d)) (pair? (cadr d)) (eq? (car (cadr d)) 'var)
          (eq? (car (cadr (cadr d))) 'l))
     #t]
    [else (exists has-local-call? d)]))

;; Does d have a node with head h?
(define (has-head? h d)
  (and (pair? d) (or (eq? (car d) h) (exists (lambda (x) (has-head? h x)) d))))

;; Join.vcore pair: y = (# n, n #) has no IR binding; each y is values.
(let* ([join (lower-each (read-ok "tests/core/golden/main/Join.vcore"))]
       [n2 (ix "n" 2)]
       [nn (vals (u n2) (u n2))]
       [con-alt (lambda (occ rhs)
                  (list 'alt (list 'acon (ghc-e "GHC.Internal.Types" occ)) '() rhs))]
       [true-alt (lambda (rhs) (con-alt "True" rhs))]
       [false-alt (lambda (rhs) (con-alt "False" rhs))]
       [zeros (vals '(lit (num int 0)) '(lit (num int 0)))])
  (check-equal! "Join: pair"
                (list 'top (top "Join" "pair" #t)
                      (fun (list (lx "b" 0) (lx "c" 1) n2)
                           (eval-in (lt "wild" 4) (use (lx "b" 0))
                                    (list 'case (u (lt "wild" 4))
                                          (list (false-alt
                                                 (eval-in (lt "wild" 5) (use (lx "c" 1))
                                                          (list 'case (u (lt "wild" 5))
                                                                (list (false-alt zeros)
                                                                      (true-alt nn)))))
                                                (true-alt nn))))))
                (lookup-occ "pair" join))
  ;; classify's shared failure branch: fail (##) is jump fail (void).
  (check! "Join: classify jumps to fail with void"
          (has-datum? (lookup-occ "classify" join) (jump (lt "fail" 2) 'void)))
  ;; Both fails are joins; fail_2 is jumped to from fail_6's rhs.
  (check-equal! "Join: classify joins" '((l "fail" 2) (l "fail" 6))
                (join-labels (lookup-occ "classify" join)))
  (check! "Join: classify jumps to fail_2 from fail_6's rhs"
          (let ([j6 (find-join '(l "fail" 6) (lookup-occ "classify" join))])
            (and j6 (has-datum? (cadddr j6) (jump (lt "fail" 2) 'void)))))
  (check! "Join: no local call left"
          (for-all (lambda (occ) (not (has-local-call? (lookup-occ occ join))))
                   '("classify" "pick" "either2" "sumTo" "unlifted")))
  (check-equal! "Join: pick joins" '((l "k" 2)) (join-labels (lookup-occ "pick" join)))
  ;; either2's y: a nullary join, no thunk.
  (check-equal! "Join: either2 joins" '((l "y" 3))
                (join-labels (lookup-occ "either2" join)))
  (check! "Join: either2 jumps to y"
          (has-datum? (lookup-occ "either2" join) (jump (lx "y" 3))))
  (check! "Join: either2 has no thunk"
          (not (has-head? 'thunk (lookup-occ "either2" join))))
  (check-equal! "Join: sumTo joinrec" '((l "go" 1))
                (join-labels (lookup-occ "sumTo" join)))
  (check! "Join: sumTo is a joinrec" (has-head? 'joinrec (lookup-occ "sumTo" join)))
  (check-equal! "Join: unlifted"
                (let* ([y3 (ix "y" 3)]
                       [inner (eval-in (lt "wild" 5) (use (lx "c" 1))
                                       (list 'case (u (lt "wild" 5))
                                             (list (false-alt '(atom (lit (num int 0))))
                                                   (true-alt (jump y3)))))])
                  (list 'top (top "Join" "unlifted" #t)
                        (fun (list (lx "b" 0) (lx "c" 1) n2)
                             (join-in y3 '()
                                      (prim-ir "+#" (list (u n2) '(lit (num int 2)))
                                               'no_effect)
                                      (eval-in (lt "wild" 4) (use (lx "b" 0))
                                               (list 'case (u (lt "wild" 4))
                                                     (list (false-alt inner)
                                                           (true-alt (jump y3)))))))))
                (lookup-occ "unlifted" join))
  ;; GHC demotes 7; pair's has no IR binding, the other 6 are joins.
  (check-equal! "Join: 6 joins" 6
                (apply + (map (lambda (r)
                                (if (pair? (cdr r)) (length (join-labels (cdr r))) 0))
                              join))))

(let ([case-res (lower-each (read-ok "tests/core/golden/main/Case.vcore"))]
      [ffi-use (lower-each (read-ok "tests/core/golden/main/FFIUse.vcore"))])
  (check! "Case: nested jumps to fail with void"
          (has-datum? (lookup-occ "nested" case-res) (jump (lt "fail" 1) 'void)))
  (check! "FFIUse: c_cbrt lowers (a let-values of the IO result)"
          (has-datum? (lookup-occ "c_cbrt" ffi-use)
                     (list (var-l "ds" 10 'zero #t) (var-l "ds" 11 'double #t)))))

;; Arity agreement: each fun top of a golden that lowers (lower-each)
;; has as many IR params as the iface's fun N (both flattened).
(for-each
 (lambda (f)
   (let* ([path (string-append "tests/core/golden/main/" f ".vcore")]
          [v (read-ok path)]
          [kinds (iface-kinds v)])
     (for-each (lambda (r)
                 (let ([d (cdr r)])
                   (when (and (pair? d) (eq? (car (caddr d)) 'fun))
                     (check-equal! (string-append f ": " (car r) " arity agrees")
                                   (cdr (assoc (car r) kinds)) (ir-top-kind d '())))))
               (lower-each v))))
 '("Reps" "Join" "Case" "FFI" "FFIUse" "Ext" "Decls"))

;; Iface agreement over every golden, entry by entry (lower-each's
;; stubs): ir->iface of the IR gives the Core-only iface's binders and
;; tycons (ifaces-agree!). An entry that does not lower raises an
;; unsupported-in-M2 error. Returns how many entries were checked.
(define (agree-golden! path)
  (let ([v (read-ok path)])
    (length
     (each-entry
      v
      (lambda (b w m)
        (let ([what (string-append path ": " (car (bind-occs b)))])
          (cond
            [(string? m)
             (check! (string-append what ": unsupported (" m ")")
                     (starts-with? m "unsupported in M2: "))
             '()]
            [else
             (ifaces-agree! what w m)
             (list b)])))))))
;; The .vcore files of tests/core/golden/main, sorted.
(define (golden-vcores)
  (filter (lambda (f) (string=? (path-extension f) "vcore"))
          (list-sort string<? (directory-list "tests/core/golden/main"))))
(let ([n (fold-left
          (lambda (n f) (+ n (agree-golden! (string-append "tests/core/golden/main/" f))))
          0
          (golden-vcores))])
  (check! (format "goldens: ~a entries agree" n) (> n 600)))
;; The goldens' static_pap tops (whole modules). Facts' $cm2 = $dmm2
;; @T $fTwoT: $dmm2 takes the dict and x.
(check-equal! "goldens: static_pap tops"
              '(("Facts.vcore" . "$cm2"))
              (fold-right
               (lambda (f acc)
                 (let ([v (read-ok (string-append "tests/core/golden/main/" f))])
                   (append (map (lambda (k) (cons f (car k)))
                                (filter (lambda (k)
                                          (and (pair? (cdr k)) (eq? (cadr k) 'pap)))
                                        (iface-kinds v)))
                           acc)))
               '()
               (golden-vcores)))
;; Facts.vcore, real GHC output: its two top recs, each def by its
;; kind. $cshowList is a call to base's $dmshowList: a thunk. $fTwoT's
;; lazy field holds $cm2, a static pap of its own group.
(let ([res (lower-each (read-ok "tests/core/golden/main/Facts.vcore"))]
      [shape (lambda (d) (list (car (caddr d)) (list-ref (cadr d) 3)))])
  (for-each (lambda (occ want)
              (check-equal! (string-append "Facts: " occ) want
                            (shape (lookup-occ occ res))))
            '("$fShowT" "$cshowList" "$fTwoT" "$cm2")
            '((con #t) (thunk #f) (con #t) (pap #t))))

;;; Literals (Note [String table] in lower-env)

;; eval h = unpackCString# in h a.
(define (unpack-ir h a)
  (eval-in h (use (list 'var (ghc-e "GHC.Internal.CString" "unpackCString#") 'lifted #f))
           (apply-ir h a)))

;; strings.vcore: str atoms anywhere, Addr# tops, one entry per bytes
;; in Core order, static cons of a str, a float, a double, a bignat.
(let* ([m (lowered-module "tests/lower/strings.vcore")]
       [tops (map ir->datum (ir:module-binds m))]
       [check! (lambda (i occ ev rhs)
                 (check-equal! (string-append "Strings: " occ)
                               (list 'top (top "Strings" occ ev) rhs)
                               (list-ref tops i)))]
       [addr-top! (lambda (i occ k)
                   (check-equal! (string-append "Strings: " occ)
                                 (list 'top (list 'var (top-e "Strings" occ) 'addr #t)
                                       (list 'string k))
                                 (list-ref tops i)))]
       [x0 (lx "x" 0)]
       [trn (ghc-e "GHC.Internal.Types" "TrNameS")])
  (check-equal! "Strings: strings in Core order, one per bytes"
                (append (map string->utf8 '("foo" "bar"))
                        (list #vu8(104 101 108 108 111 0 255))
                        (map string->utf8
                             '("baz" "loc" "scr" "" "Shape" "main" "Strings")))
                (ir:module-strings m))
  (check! 0 "foo1" #t (fun (list x0) (unpack-ir (lt "h" 1) '(str 0))))
  (check! 1 "foo2" #f (thunk (unpack-ir (lt "h" 0) '(str 0))))
  (check! 2 "bar" #f (thunk (unpack-ir (lt "h" 0) '(str 1))))
  (addr-top! 3 "hello" 2)
  (check! 4 "useHello" #f
          (thunk (unpack-ir (lt "h" 0)
                            (u (list 'var (top-e "Strings" "hello") 'addr #t)))))
  ;; The bytes of foo1's string: the same index.
  (addr-top! 5 "fooTop" 0)
  (check! 7 "inThunk" #t
          (fun (list x0)
               (let-in (lx "a" 2) (thunk (unpack-ir (lt "h" 1) '(str 3)))
                       (call (top "Strings" "idS" #t) (u (lx "a" 2))))))
  (check! 8 "localLet" #t
          (fun (list x0)
               (eval-in (var-l "s" 1 'addr #t) '(atom (str 4))
                        (unpack-ir (lt "h" 2) (u (var-l "s" 1 'addr #t))))))
  ;; s is an alias of the str: a case of it, default only.
  (check! 9 "scrut" #t
          (fun (list x0)
               (list 'case '(str 5)
                     (list (list 'alt 'default '() (unpack-ir (lt "h" 2) '(str 5)))))))
  (check! 10 "empty" #f (thunk (unpack-ir (lt "h" 0) '(str 6))))
  (check! 11 "name" #t (con-ir trn '(str 7)))
  ;; TrNameS of a str is no atom: no hoisting, so a CAF.
  (check! 12 "mod" #f
          (thunk (let-in (lt "a" 0) (con-ir trn '(str 8))
                         (let-in (lt "a" 1) (con-ir trn '(str 9))
                                 (let-in (lt "r" 2)
                                         (con-ir (ghc-e "GHC.Internal.Types" "Module")
                                                 (u (lt "a" 0)) (u (lt "a" 1)))
                                         (use (lt "r" 2)))))))
  ;; Float literals stay exact.
  (check! 13 "dbl" #t (con-ir (ghc-e "GHC.Internal.Types" "D#") '(lit (num double 1/10))))
  (check! 14 "flt" #t (con-ir (ghc-e "GHC.Internal.Types" "F#") '(lit (num float -3/2))))
  (check! 15 "big" #t (con-ir (ghc-e "GHC.Internal.Bignum.Integer" "IP")
                              '(lit (bignat 18446744073709551616))))
  (check-equal! "Strings: 16 tops" 16 (length tops)))

;; Lits.vcore, real GHC output, binding by binding: every entry lowers.
;; Float and double literals are exact, bignats are lit atoms, strings
;; str atoms. $dKnownNat is a CAF: its arg is a cast of a con app.
(let* ([v (read-ok "tests/core/golden/main/Lits.vcore")]
       [res (lower-each v)]
       [has! (lambda (occ x)
               (check! (format "Lits: ~a has ~s" occ x)
                       (has-datum? (lookup-occ occ res) x)))]
       [ig (lambda (occ) (ghc-e "GHC.Internal.Bignum.Integer" occ))]
       [two-64 18446744073709551616])
  (for-each (lambda (r)
              (check! (string-append "Lits: " (car r) " lowers") (pair? (cdr r))))
            res)
  (has! "floats" '(lit (num float -3/2)))
  (has! "floats" (list 'lit (list 'num 'float (expt 10 40))))
  (has! "doubles" '(lit (num double 1/10)))
  (has! "doubles" (list 'lit (list 'num 'double (expt 10 300))))
  (has! "doubles" (list 'lit (list 'num 'double (/ 1 (expt 10 300)))))
  (has! "naturals" (con-ir (ig "IP") (list 'lit (list 'bignat two-64))))
  (let ([big (list 'lit (list 'bignat two-64))]
        [tup (ghc-e "GHC.Internal.Tuple" "(,,)")]
        [a0 (lt "a" 0)]
        [a1 (lt "a" 1)]
        [a2 (lt "a" 2)]
        [r3 (lt "r" 3)])
    (check-equal! "Lits: integers"
                  (list 'top (top "Lits" "integers" #f)
                        (thunk
                         (let-in a0 (con-ir (ig "IS") '(lit (num int 5)))
                                 (let-in a1 (con-ir (ig "IP") big)
                                         (let-in a2 (con-ir (ig "IN") big)
                                                 (let-in r3
                                                         (con-ir tup (u a0) (u a1) (u a2))
                                                         (use r3)))))))
                  (lookup-occ "integers" res)))
  (check-equal! "Lits: $dKnownNat"
                (list 'top (top "Lits" "$dKnownNat" #f)
                      (thunk (let-in (lt "r" 0)
                                     (con-ir (ghc-e "GHC.Internal.Bignum.Natural" "NB")
                                             (list 'lit (list 'bignat two-64)))
                                     (use (lt "r" 0)))))
                (lookup-occ "$dKnownNat" res))
  (has! "addrs" (con-ir (ghc-e "GHC.Internal.Ptr" "Ptr") '(str 0)))
  (has! "addrs" (con-ir (ghc-e "GHC.Internal.Ptr" "Ptr") '(str 1)))
  ;; The whole module: its strings.
  (check-equal! "Lits: strings"
                (list #vu8(97 0 233 255) #vu8() #vu8(97 192 128 195 169)
                      (string->utf8 "main") (string->utf8 "Lits"))
                (ir:module-strings (lower-with-stubs v))))
(agree! "tests/lower/strings.vcore")
(agree! "tests/core/golden/main/Lits.vcore")
;; lower-each keeps the Addr# tops: hello and fooTop are the only
;; strings left, in that order.
(let ([res (lower-each (read-ok "tests/lower/strings.vcore"))])
  (check-equal! "Strings, each: hello"
                (list 'top (list 'var (top-e "Strings" "hello") 'addr #t) '(string 0))
                (lookup-occ "hello" res))
  (check-equal! "Strings, each: fooTop"
                (list 'top (list 'var (top-e "Strings" "fooTop") 'addr #t) '(string 1))
                (lookup-occ "fooTop" res)))

;;; Tops (Note [Top kinds] in (vhc backend rep))

;; statics.vcore: each top by its kind, rec defs too. A static con or
;; pap has its var evaluated, so a use is not forced; a CAF is a thunk.
(let* ([m "Statics"]
       [mod (lowered-module "tests/lower/statics.vcore")]
       [tops (map ir->datum (ir:module-binds mod))]
       [s (lambda (occ) (top m occ #t))]
       [c (lambda (occ) (top m occ #f))]
       [own (lambda (occ) (top-e m occ))]
       [ihash (ghc-e "GHC.Internal.Types" "I#")]
       [colon (ghc-e "GHC.Internal.Types" ":")]
       [w1 '(lit (num word64 15249990373676710204))]
       [w2 '(lit (num word64 13069428008618533387))]
       [id-fun (lambda (p y) (fun (list p) (tail-force p y)))]
       [check-top-at! (lambda (i occ ev rhs)
                 (check-equal! (string-append "Statics: " occ)
                               (list 'top (top m occ ev) rhs)
                               (list-ref tops i)))])
  (check-top-at! 0 "a0" #t (con-ir (own "A")))
  (check-top-at! 1 "nm" #t (con-ir (own "TNS") '(str 0)))
  ;; As GHC's $tc records: word64 literals above 2^63, kept exact.
  (check-top-at! 2 "tc" #t
          (con-ir (own "TC") w1 w2 (u (s "a0")) (u (s "nm")) (lit 0) (u (s "a0"))))
  ;; A nested con: a CAF (no hoisting).
  (check-top-at! 3 "tcS" #f
          (thunk (let-in (lt "a" 0) (con-ir (own "TNS") '(str 0))
                         (let-in (lt "r" 1)
                                 (con-ir (own "TC") w1 w2 (u (s "a0")) (u (lt "a" 0))
                                         (lit 0) (u (s "a0")))
                                 (use (lt "r" 1))))))
  (check-top-at! 4 "one" #t (con-ir ihash (lit 1)))
  ;; xs = 1 : xs is a CAF: I# 1# is no atom. Its thunk names xs.
  (check-top-at! 5 "xs" #f
          (thunk (let-in (lt "a" 0) (con-ir ihash (lit 1))
                         (let-in (lt "r" 1) (con-ir colon (u (lt "a" 0)) (u (c "xs")))
                                 (use (lt "r" 1))))))
  ;; ys = one : ys is static, its lazy field the top itself.
  (check-top-at! 6 "ys" #t (con-ir colon (u (s "one")) (u (s "ys"))))
  (check-top-at! 7 "g1" #t (id-fun (lx "t" 0) (lt "y" 1)))
  ;; Two CAFs of a rec.
  (check-top-at! 8 "ca" #f (thunk (call (s "g1") (u (c "cb")))))
  (check-top-at! 9 "cb" #f (thunk (call (s "g1") (u (c "ca")))))
  ;; A rec of a static con, a fun and a CAF (a con's lazy field).
  (check-top-at! 10 "dk" #t (con-ir (own "K2") (u (s "m1")) (u (c "m2"))))
  (check-top-at! 11 "m1" #t (id-fun (lx "t" 0) (lt "y" 1)))
  (check-top-at! 12 "m2" #f (thunk (call (s "g1") (u (s "dk")))))
  (check-top-at! 13 "op" #t (id-fun (lx "d" 2) (lt "y" 3)))
  ;; $fUCT = C:UC @T $cop: a CAF alias, no force ($cop is a fun).
  (check-top-at! 14 "$fUCT" #f (thunk (use (s "$cop"))))
  ;; $cop x = op @T $fUCT x: $fUCT is an alias top of $cop, so a call
  ;; of $cop (S06.T01e). The source loops either way.
  (check-top-at! 15 "$cop" #t (fun (list (lx "x" 0)) (call (s "$cop") (u (lx "x" 0)))))
  (check-top-at! 16 "$WUR" #t (con-ir (own "UR")))
  ;; As unsafeEqualityProof: a cast of a static top, a CAF alias.
  (check-top-at! 17 "proof" #f (thunk (use (s "$WUR"))))
  ;; selfx = selfx: a CAF that forces itself (<<loop>>, as GHC).
  (check-top-at! 18 "selfx" #f (thunk (tail-force (c "selfx") (lt "y" 0))))
  (check-top-at! 19 "f2" #t
          (fun (list (ix "n" 0) (lx "t" 1)) (tail-force (lx "t" 1) (lt "y" 2))))
  ;; A static pap: its var is evaluated.
  (check-top-at! 20 "p" #t (pap-ir (s "f2") (lit 3)))
  ;; A pap is a value: it may go in a strict field.
  (check-top-at! 21 "sp" #t (con-ir (own "S") (lit 0) (u (s "p"))))
  ;; A use of a static pap is not forced.
  (check-top-at! 22 "useP" #t (fun (list (lx "t" 0)) (use (s "p"))))
  (check-top-at! 23 "f0" #t
          (fun (list (var-l "u" 0 'zero #t) (lx "t" 1))
               (tail-force (lx "t" 1) (lt "y" 2))))
  ;; (##) is no static atom: a CAF.
  (check-top-at! 24 "p0" #f
                 (thunk (let-in (lt "p" 0) (pap-ir (s "f0") 'void) (use (lt "p" 0)))))
  ;; An imported head: a CAF, by design (D216).
  (check-top-at! 25 "pe" #f
          (thunk (eval-in (lt "h" 0)
                          (use (list 'var (ghc-e "GHC.Internal.Base" "const") 'lifted #f))
                          (apply-ir (lt "h" 0) (u (s "a0"))))))
  ;; A bare fun: a CAF alias.
  (check-top-at! 26 "p2" #f (thunk (use (s "f2"))))
  (check-top-at! 27 "f2s" #t
          (fun (list (var-l "a" 0 'addr #t) (lx "t" 1))
               (tail-force (lx "t" 1) (lt "y" 2))))
  ;; A static pap of a str atom.
  (check-top-at! 28 "pp" #t (pap-ir (s "f2s") '(str 1)))
  (check-top-at! 29 "f3" #t
                 (fun (list (lx "x" 0) (lx "t" 1)) (tail-force (lx "t" 1) (lt "y" 2))))
  ;; A cycle through a strict field (s1's) and a pap arg (pz's): both
  ;; static, codegen patches the pap arg.
  (check-top-at! 30 "s1" #t (con-ir (own "S") (lit 0) (u (s "pz"))))
  (check-top-at! 31 "pz" #t (pap-ir (s "f3") (u (s "s1"))))
  (check-equal! "Statics: 32 tops" 32 (length tops))
  (check-equal! "Statics: strings" (list (string->utf8 "Shape") (string->utf8 "P"))
                (ir:module-strings mod)))
(agree! "tests/lower/statics.vcore")
;; The kinds, as the iface has them.
(check-equal! "Statics: iface kinds"
              (list (cons "p" '(pap 1))
                    (cons "pp" '(pap 1))
                    (cons "sp" (list 'con (top-e "Statics" "S")))
                    (cons "ys" (list 'con (ghc-e "GHC.Internal.Types" ":")))
                    (cons "xs" 'caf)
                    (cons "s1" (list 'con (top-e "Statics" "S")))
                    (cons "pz" '(pap 1)))
              (let ([kinds (iface-kinds (read-clean "tests/lower/statics.vcore"))])
                (map (lambda (o) (assoc o kinds)) '("p" "pp" "sp" "ys" "xs" "s1" "pz"))))
;; lower-each on a module with recs: each def is found by offset.
(let ([res (lower-each (read-ok "tests/lower/statics.vcore"))])
  (check-equal! "Statics, each: the occs"
                '("a0" "nm" "tc" "tcS" "one" "xs" "ys" "g1" "ca" "cb" "dk" "m1" "m2"
                  "op" "$fUCT" "$cop" "$WUR" "proof" "selfx" "f2" "p" "sp" "useP" "f0"
                  "p0" "pe" "p2" "f2s" "pp" "f3" "s1" "pz")
                (map car res))
  (check-equal! "Statics, each: m2"
                (list 'top (top "Statics" "m2" #f)
                      (thunk (call (top "Statics" "g1" #t) (u (top "Statics" "dk" #t)))))
                (lookup-occ "m2" res)))

;;; Alias tops (S06.T01e, Note [Alias tops] in (vhc backend lower-env))

;; aliases.vcore: a call of an own alias top calls its target. The
;; alias top stays a CAF, and an atom use still names it. A cycle, a
;; worker, a primop and an alias of a CAF that does work stay applies.
(let* ([m "Aliases"]
       [tops (map ir->datum
                  (ir:module-binds (lowered-module "tests/lower/aliases.vcore")))]
       [s (lambda (occ) (top m occ #t))]
       [c (lambda (occ) (top m occ #f))]
       [x0 (lx "x" 0)]
       [const-v (list 'var (ghc-e "GHC.Internal.Base" "const") 'lifted #f)]
       ;; eval h = f in apply h as
       [app-of (lambda (f h . as) (eval-in h (use f) (list 'apply h as)))]
       [check-occ! (lambda (occ ev rhs)
                     (check-equal! (string-append "Aliases: " occ)
                                   (list 'top (top m occ ev) rhs)
                                   (or (find (lambda (t) (equal? (cadr t) (top m occ ev)))
                                             tops)
                                       'missing)))])
  (check-occ! "a1" #f (thunk (use (s "f2"))))
  (check-occ! "c1" #t (fun (list x0) (call (s "f2") (u x0) (u x0))))
  (check-occ! "c2" #t (fun (list x0) (let-in (lt "p" 1) (pap-ir (s "f2") (u x0))
                                            (use (lt "p" 1)))))
  ;; Over-applied: call g1, then apply its value.
  (check-occ! "c4" #t (fun (list x0 (lx "y" 1))
                           (eval-in (lt "r" 2) (call (s "g1") (u x0))
                                    (apply-ir (lt "r" 2) (u (lx "y" 1))))))
  ;; A chain: a2 = a1 calls f2. a2's own thunk still forces a1.
  (check-occ! "a2" #f (thunk (tail-force (c "a1") (lt "y" 0))))
  (check-occ! "c3" #t (fun (list x0) (call (s "f2") (u x0) (u x0))))
  ;; A type app, and a cast of one.
  (check-occ! "a3" #f (thunk (use (s "idp"))))
  (check-occ! "c5" #t (fun (list x0) (call (s "idp") (u x0))))
  (check-occ! "a3c" #f (thunk (use (s "idp"))))
  (check-occ! "c5c" #t (fun (list x0) (call (s "idp") (u x0))))
  ;; An erased worker of a cast, used through a cast.
  (check-occ! "a4" #f (thunk (use (s "idI"))))
  (check-occ! "c6" #t (fun (list x0) (call (s "idI") (u x0))))
  ;; No alias: a bare worker, a cycle, s = s.
  (check-occ! "cn" #t (fun (list (lx "f" 0)) (app-of (c "an") (lt "h" 1) (u (lx "f" 0)))))
  (check-occ! "b1" #f (thunk (tail-force (c "b2") (lt "y" 0))))
  (check-occ! "b2" #f (thunk (tail-force (c "b1") (lt "y" 1))))
  (check-occ! "c8" #t (fun (list x0) (app-of (c "b1") (lt "h" 1) (u x0))))
  (check-occ! "c9" #t (fun (list x0) (app-of (c "s") (lt "h" 1) (u x0))))
  ;; a5 = k, k a CAF that does work: k is forced, so still shared.
  (check-occ! "a5" #f (thunk (tail-force (c "k") (lt "y" 0))))
  (check-occ! "c10" #t (fun (list x0) (app-of (c "k") (lt "h" 1) (u x0))))
  ;; A caf stub: an apply of the import.
  (check-occ! "c11" #t (fun (list x0) (app-of const-v (lt "h" 1) (u x0) (u x0))))
  ;; A worker and a primop are no targets.
  (check-occ! "cj" #t (fun (list (ix "n" 0)) (app-of (c "aj") (lt "h" 1) (u (ix "n" 0)))))
  (check-occ! "cp" #t (fun (list (ix "x" 0) (ix "y" 1))
                           (app-of (c "ap") (lt "h" 2) (u (ix "x" 0)) (u (ix "y" 1)))))
  ;; let h = a1 x: a pap value, no thunk. let y = a1: a call of f2.
  (check-occ! "c12" #t (fun (list x0) (let-in (lt "h" 1) (pap-ir (s "f2") (u x0))
                                             (apply-ir (lt "h" 1) (u x0)))))
  (check-occ! "c13" #t (fun (list x0) (call (s "f2") (u x0) (u x0))))
  ;; An atom use names a1, not evaluated.
  (check-occ! "c14" #t
              (fun (list (lx "g" 0)) (app-of (lx "g" 0) (lt "h" 1) (u (c "a1")))))
  ;; A unary dictionary alias and an alias of a unary op.
  (check-occ! "$fUCInt" #f (thunk (use (s "$cop"))))
  (check-occ! "myop" #f (thunk (use (s "op"))))
  (check-occ! "um" #t (fun (list x0) (call (s "$cop") (u x0))))
  (check-occ! "us" #t (fun (list (lx "d" 0)) (tail-force (lx "d" 0) (lt "y" 1))))
  (check-occ! "b3" #f (thunk (tail-force (c "b1") (lt "y" 0))))
  ;; Over-applied through a dict alias of a polymorphic $copP: the
  ;; Int# arg's slot is op's (int), so an eval, not a raise.
  (check-occ! "uo" #t
              (fun (list (lx "g" 0) (ix "x" 1))
                   (eval-in (ix "a" 3)
                            (list 'join '(l "y" 2) '()
                                  (prim-ir "+#" (list (u (ix "x" 1)) (lit 1)) 'no_effect)
                                  '(jump (l "y" 2) ()))
                            (eval-in (lt "r" 4) (call (s "$copP") (u (lx "g" 0)))
                                     (apply-ir (lt "r" 4) (u (ix "a" 3)))))))
  ;; A dict whose target is a CAF (k, through $ccop) or an import (id).
  (check-occ! "uk" #t (fun (list x0) (app-of (c "k") (lt "h" 1) (u x0))))
  (check-occ! "ui" #t
              (fun (list x0)
                   (app-of (list 'var (ghc-e "GHC.Internal.Base" "id") 'lifted #f)
                           (lt "h" 1) (u x0))))
  ;; A local alias of the dict: call $cop.
  (check-occ! "ul" #t (fun (list x0) (call (s "$cop") (u x0))))
  (check-equal! "Aliases: 52 tops" 52 (length tops)))
(agree! "tests/lower/aliases.vcore")
;; top-alias: the target of each alias top, none for the rest.
(let ([aenv (lower-env-with-stubs (read-clean "tests/lower/aliases.vcore"))]
      [own (lambda (occ) (top-e "Aliases" occ))])
  (define (target occ)
    (let ([t (top-alias aenv (e-name "Aliases" occ))])
      (if t (ir->datum t) 'none)))
  (check-equal! "top-alias: the alias tops"
                (list (own "f2") (own "f2") (own "idp") (own "idp") (own "idI") (own "k")
                      (ghc-e "GHC.Internal.Base" "const") (own "g1") (own "$cop")
                      (own "op")
                      (own "$copP") (own "k") (own "k") (ghc-e "GHC.Internal.Base" "id"))
                (map target '("a1" "a2" "a3" "a3c" "a4" "a5" "a6" "a7" "$fUCInt" "myop"
                              "$fUCP" "$ccop" "$fUCK" "$fUCI")))
  (check-equal! "top-alias: no alias"
                '(none none none none none none none none none)
                (map target '("an" "aj" "ap" "b1" "b2" "b3" "s" "k" "f2")))
  (check-equal! "top-alias: an l name" 'none
                (let ([t (top-alias aenv (core:make-l "x" 0))]) (if t t 'none))))
;; The alias tops are CAFs in the iface.
(let ([occs '("a1" "a2" "a3" "a3c" "a4" "a5" "a6" "a7" "$fUCInt" "myop" "$fUCP"
              "$ccop" "$fUCK" "$fUCI")])
  (check-equal! "Aliases: alias tops are cafs"
                (map (lambda (o) (cons o 'caf)) occs)
                (let ([kinds (iface-kinds (read-clean "tests/lower/aliases.vcore"))])
                  (map (lambda (o) (assoc o kinds)) occs))))

;; An Addr# def in a top rec (lint rejects it, but both sides agree):
;; a string top, unlifted in the iface.
(let* ([addr-ty (core:make-tcon (ghc "GHC.Internal.Prim" "Addr#") '())]
       [b (core:make-id (e-name "Exprs" "hs") addr-ty core:addr #f)]
       [hi (core:make-lit (core:make-string (string->utf8 "hi")))]
       [v (with-binds (list (core:make-rec (list (core:make-def b hi)))))])
  (check-equal! "Addr# def in a top rec"
                (list (list 'top '(var (e "main" "Exprs" "hs") addr #t) '(string 0)))
                (map ir->datum (ir:module-binds (lower-with-stubs v))))
  (check-equal! "Addr# def in a top rec: iface" (list (cons "hs" 'unlifted))
                (iface-kinds v)))

;; A pap whose params left are all of rep (tuple) (0 wide) would be
;; saturated: f = \y (u :: (tuple)) -> y; p = f a is a caf on both sides.
(let* ([y (core:make-id (core:make-l "y" 0) int-ty core:lifted #f)]
       [ut (core:make-id (core:make-l "u" 1) int-ty (core:make-tuple '()) #f)]
       [f (core:make-nonrec (int-id (e-name "Exprs" "f"))
                            (core:make-lam (list y ut)
                                           (core:make-var (core:make-l "y" 0))))]
       [a (core:make-nonrec (int-id (e-name "Exprs" "a"))
                            (core:make-lit (core:make-num core:int 0)))]
       [p (core:make-nonrec (int-id (e-name "Exprs" "p"))
                            (core:make-app (core:make-var (e-name "Exprs" "f"))
                                           (list (core:make-var (e-name "Exprs" "a")))))]
       [v (with-binds (list f a p))])
  (check-equal! "zero-wide pap: iface" 'caf (cdr (assoc "p" (iface-kinds v))))
  (check-equal! "zero-wide pap: a thunk" 'thunk
                (car (caddr (ir->datum
                             (list-ref (ir:module-binds (lower-with-stubs v)) 2))))))

;;; The IR lint and printer over the corpus

;; The IR heads (term functors) in x, and the known_calls flags of its
;; funs, added to the sets heads and flags.
(define (note-heads! heads flags x)
  (cond
    [(compound? x)
     (hashtable-set! heads (term-functor x) #t)
     (when (ir:fun? x) (hashtable-set! flags (ir:fun-known_calls x) #t))
     (vector-for-each (lambda (y) (note-heads! heads flags y)) (term-args x))]
    [(pair? x) (for-each (lambda (y) (note-heads! heads flags y)) x)]
    [(symbol? x) (hashtable-set! heads x #t)]
    [else (void)]))

;; The .vcore files of dir, sorted, with their dir.
(define (vcores-in dir)
  (map (lambda (f) (string-append dir "/" f))
       (filter (lambda (f) (string=? (path-extension f) "vcore"))
               (list-sort string<? (directory-list dir)))))

;; Every golden that lowers as a whole passes the lint and prints
;; back. With the tests/lower fixtures (lowered-module), the corpus
;; has every IR constructor, all four effects, and known_calls #t and
;; #f. module is the container, so not counted.
(let ([heads (make-eq-hashtable)]
      [flags (make-eqv-hashtable)]
      [whole 0])
  (for-each
   (lambda (path)
     (let* ([v (read-ok path)]
            [m (guard (c [(message-condition? c) (condition-message c)])
                 (lower-with-stubs v))])
       (unless (string? m)
         (when (starts-with? path "tests/core/golden")
           (set! whole (+ whole 1))
           (lints-clean! path v m))
         (note-heads! heads flags (list (ir:module-binds m) (ir:module-capis m)
                                        (ir:module-fexports m))))))
   (append (vcores-in "tests/lower") (vcores-in "tests/core/golden/main")))
  (check-equal! "goldens: 37 lower as a whole" 37 whole)
  (let* ([schema (call-with-input-file ir-schema-path read)]
         [tagged? (lambda (tag) (lambda (x) (and (pair? x) (eq? (car x) tag))))]
         [functors (fold-right
                    (lambda (t acc)
                      (append (map caddr (filter (tagged? 'constructor) t)) acc))
                    '()
                    (filter (tagged? 'type) (cddr schema)))])
    (check-equal! "corpus: every IR constructor" '()
                  (filter (lambda (f) (not (or (eq? f 'ir__module)
                                               (hashtable-contains? heads f))))
                          functors))
    (check! "corpus: the schema has constructors" (> (length functors) 30)))
  (check-equal! "corpus: known_calls #t and #f" '(#t #t)
                (list (hashtable-contains? flags #t) (hashtable-contains? flags #f))))

;; The module text: a module line, a str line per string, a top line
;; per top (Note [IR text] in (vhc backend ir-print)).
(let* ([m (lowered-module "tests/lower/strings.vcore")]
       [text (call-with-string-output-port (lambda (out) (print-ir-module out m)))]
       [ds (let ([in (open-string-input-port text)])
             (let loop ()
               (let ([d (read in)])
                 (if (eof-object? d) '() (cons d (loop))))))]
       [n (length (ir:module-strings m))])
  (check-equal! "module text: header" '(module "main" "Strings" 1) (car ds))
  (check-equal! "module text: strings"
                (map (lambda (bv i) (list 'str i bv)) (ir:module-strings m) (iota n))
                (list-head (cdr ds) n))
  (check-equal! "module text: tops"
                (map (lambda (t) (ir-datum->print-datum (ir->datum t)))
                     (ir:module-binds m))
                (list-tail (cdr ds) n))
  (check-equal! "module text: one line per form" (length ds)
                (length (filter (lambda (c) (char=? c #\newline)) (string->list text)))))

;;; Imported calls (S04.T06c, Note [Imported functions] in lower-env)

;; xcall.vcore against the real iface of xcalllib.vcore (its stubs for
;; the rest): calls and paps by atoms, and evaluated flags by kind.
(define xlib-v (read-clean "tests/codegen/xcalllib.vcore"))
(define xlib-iface (ir->iface (lower-with-stubs xlib-v) 0 0))
(define xcall-v (read-clean "tests/codegen/xcall.vcore"))
(define xcall-imports (stub-imports-with xcall-v (list xlib-iface)))
(define xcall-m (lower-vcore xcall-v xcall-imports))
(define xcall-tops (map ir->datum (ir:module-binds xcall-m)))

(check-equal! "xlib: the kinds of its iface"
              '(("add2" fun 2) ("addL" fun 2) ("adder" fun 1) ("cafF" caf) ("cafV" caf)
                ("constL" fun 2) ("ioN" fun 2)
                ("one" static_con (e "ghc-internal" "GHC.Internal.Types" "I#"))
                ("pairSum" fun 3) ("st" fun 2) ("twiceL" fun 2) ("unitArg" fun 1))
              (map (lambda (b)
                     (cons (iface:binder-occ b)
                           (let ([k (ir->datum (iface:binder-kind b))])
                             (if (pair? k) k (list k)))))
                   (iface:iface-binders xlib-iface)))
(check-equal! "xcall: IR lint" '()
              (map lint-problem->string
                   (lint-ir (vcore->lint-env xcall-v xcall-imports) xcall-m)))
(prints-back! "xcall" xcall-m)
(idempotent! "xcall" xcall-m)

(let* ([m "XCall"]
       [check! (lambda (i occ rhs) (check-top! xcall-tops m i occ rhs))]
       [lib (lambda (occ ev) (list 'var (list 'e "main" "XLib" occ) 'lifted ev))]
       [x0 (ix "x" 0)])
  (check! 0 "useAdd" (fun (list x0) (call (lib "add2" #t) (u x0) (lit 10))))
  (check! 1 "papAdd"
          (fun (list x0)
               (let-in (lt "p" 1) (pap-ir (lib "add2" #t) (u x0)) (use (lt "p" 1)))))
  (check! 2 "useAdder"
          (fun (list x0 (ix "y" 1))
               (eval-in (lt "r" 2) (call (lib "adder" #t) (u x0))
                        (apply-ir (lt "r" 2) (u (ix "y" 1))))))
  (check! 3 "useSt" (fun (list (ix "n" 0)) (call (lib "st" #t) 'void (u (ix "n" 0)))))
  (check! 4 "usePair"
          (fun (list (ix "a" 0) (ix "b" 1))
               (call (lib "pairSum" #t) (u (ix "a" 0)) (u (ix "b" 1)) (lit 2))))
  (check! 5 "papPair"
          (fun (list (ix "a" 0) (ix "b" 1))
               (let-in (lt "p" 2)
                       (pap-ir (lib "pairSum" #t) (u (ix "a" 0)) (u (ix "b" 1)))
                       (use (lt "p" 2)))))
  (check! 6 "useUnit" (fun (list x0) (call (lib "unitArg" #t) 'void)))
  ;; A static_con needs no force; a caf does.
  (check! 8 "useOne"
          (fun (list x0)
               (eval-in (ix "n" 2) (use (lib "one" #t))
                        (prim-ir "+#" (list (u (ix "n" 2)) (u x0)) 'no_effect))))
  (check! 9 "mkS"
          (fun (list x0) (let-in (lt "r" 1) (con-ir (top-e m "S") (u (lib "one" #t)))
                                 (use (lt "r" 1)))))
  (check! 11 "useCaf"
          (fun (list x0)
               (eval-in (lt "w" 1) (use (lib "cafV" #f))
                        (eval-in (ix "n" 2) (use (lt "w" 1))
                                 (prim-ir "+#" (list (u (ix "n" 2)) (u x0))
                                          'no_effect)))))
  ;; nospec @Int one is one.
  (check-equal! "XCall: useNospec is useOne" (caddr (list-ref xcall-tops 8))
                (caddr (list-ref xcall-tops 12)))
  ;; A pap of an imported fun at the top is a caf (D216).
  (check-equal! "XCall: papTop"
                (list 'top (top m "papTop" #f)
                      (thunk (let-in (lt "p" 0) (pap-ir (lib "add2" #t) (lit 5))
                                     (use (lt "p" 0)))))
                (list-ref xcall-tops 13))
  ;; An imported fun under-applied is a pap value (S06.T01d): no thunk,
  ;; h evaluated, so no eval before the apply.
  (let ([ihash '(e "ghc-internal" "GHC.Internal.Types" "I#")]
        [h1 (lt "h" 1)]
        [n0 (ix "n" 0)])
    (define (unbox-int w r x)
      (eval-in w x (eval-in r (use w) (use r))))
    (check! 14 "letPapI"
            (fun (list x0) (let-in h1 (pap-ir (lib "add2" #t) (u x0))
                                   (apply-ir h1 (lit 3)))))
    ;; The con arg is bound outside the pap.
    (check! 15 "letPapCon"
            (fun (list n0 (ix "acc" 1))
                 (let-in (lt "a" 5) (con-ir ihash (u n0))
                         (let-in (lt "h" 2) (pap-ir (lib "addL" #t) (u (lt "a" 5)))
                                 (unbox-int (lt "w" 3) (ix "r" 4)
                                        (let-in (lt "a" 6) (con-ir ihash (u (ix "acc" 1)))
                                                (call (lib "twiceL" #t) (u (lt "h" 2))
                                                      (u (lt "a" 6)))))))))
    ;; A lazy arg.
    (check! 16 "argPap"
            (fun (list x0)
                 (unbox-int (lt "w" 1) (ix "r" 2)
                        (let-in (lt "a" 3) (con-ir ihash (u x0))
                                (let-in (lt "a" 4) (pap-ir (lib "addL" #t) (u (lt "a" 3)))
                                        (let-in (lt "a" 5) (con-ir ihash (u x0))
                                                (call (lib "twiceL" #t) (u (lt "a" 4))
                                                      (u (lt "a" 5)))))))))
    ;; Saturated: a thunk.
    (check! 17 "satLet"
            (fun (list x0)
                 (let-in (lx "h" 1) (thunk (let-in (lt "a" 4) (con-ir ihash (u x0))
                                           (let-in (lt "a" 5) (con-ir ihash (u x0))
                                                   (call (lib "addL" #t) (u (lt "a" 4))
                                                         (u (lt "a" 5))))))
                         (unbox-int (lt "w" 2) (ix "r" 3) (use (lx "h" 1))))))
    ;; A tuple slot: a thunk.
    (check! 18 "pairLet"
            (fun (list (ix "a" 0) (ix "b" 1))
                 (let-in (lx "h" 2)
                         (thunk (let-in (lt "p" 3)
                                        (pap-ir (lib "pairSum" #t)
                                                (u (ix "a" 0)) (u (ix "b" 1)))
                                        (use (lt "p" 3))))
                         (eval-in (lt "h" 4) (use (lx "h" 2))
                                  (apply-ir (lt "h" 4) (lit 2))))))
    ;; A caf head: a thunk.
    (check! 19 "cafLet"
            (fun (list x0)
                 (let-in (lx "h" 1)
                         (thunk (eval-in (lt "h" 4) (use (lib "cafF" #f))
                                         (let-in (lt "a" 5) (con-ir ihash (u x0))
                                                 (apply-ir (lt "h" 4) (u (lt "a" 5))))))
                         (unbox-int (lt "w" 2) (ix "r" 3) (use (lx "h" 1))))))
    ;; In a rec group: h a pap value of the group, t a thunk.
    (check! 20 "recPap"
            (fun (list x0)
                 (let-in (lt "k" 1) (con-ir ihash (u x0))
                         (list 'letrec
                               (list (list 'bind (lt "h" 2)
                                           (pap-ir (lib "addL" #t) (u (lt "k" 1))))
                                     (list 'bind (lx "t" 3)
                                           (thunk (apply-ir (lt "h" 2) (u (lt "k" 1))))))
                               (unbox-int (lt "w" 4) (ix "r" 5) (use (lx "t" 3)))))))
    ;; An ok-for-spec unlifted arg: its eval goes before the pap.
    (check! 21 "pSpec"
            (fun (list x0)
                 (eval-in (ix "a" 2) (prim-ir "+#" (list (u x0) (lit 1)) 'no_effect)
                          (let-in h1 (pap-ir (lib "add2" #t) (u (ix "a" 2)))
                                  (apply-ir h1 (lit 3))))))
    ;; quotInt# can fail: a thunk, never forced.
    (check! 22 "pNoSpec"
            (fun (list x0)
                 (let-in (lx "h" 1)
                         (thunk (eval-in (ix "a" 2)
                                         (prim-ir "quotInt#" (list (u x0) (lit 0))
                                                  'can_fail)
                                         (let-in (lt "p" 3)
                                                 (pap-ir (lib "add2" #t) (u (ix "a" 2)))
                                                 (use (lt "p" 3)))))
                         (list 'atom (lit 5)))))
    ;; The same unlifted arg in a rec group: a thunk (lazy floats).
    (check! 23 "pRecUnl"
            (fun (list x0)
                 (list 'letrec
                       (list (list 'bind (lx "h" 1)
                                   (thunk (eval-in (ix "a" 2)
                                                   (prim-ir "+#" (list (u x0) (lit 1))
                                                            'no_effect)
                                                   (let-in (lt "p" 3)
                                                           (pap-ir (lib "add2" #t)
                                                                   (u (ix "a" 2)))
                                                           (use (lt "p" 3)))))))
                       (eval-in (lt "h" 4) (use (lx "h" 1))
                                (apply-ir (lt "h" 4) (lit 3))))))
    ;; A local alias of add2: a pap of add2.
    (check! 24 "pAlias"
            (fun (list x0) (let-in (lt "h" 2) (pap-ir (lib "add2" #t) (u x0))
                                   (apply-ir (lt "h" 2) (lit 3)))))
    ;; A pap whose arg is a thunk of its own group.
    (check! 25 "pRecArg"
            (fun (list x0)
                 (let-in (lt "k" 1) (con-ir ihash (u x0))
                         (list 'letrec
                               (list (list 'bind (lt "h" 2)
                                           (pap-ir (lib "addL" #t) (u (lx "t" 3))))
                                     (list 'bind (lx "t" 3)
                                           (thunk (call (lib "addL" #t) (u (lt "k" 1))
                                                        (u (lt "k" 1))))))
                               (unbox-int (lt "w" 4) (ix "r" 5)
                                          (apply-ir (lt "h" 2) (u (lt "k" 1))))))))
    ;; A pap in a strict field: no force.
    (let ([w (lt "w" 1)]
          [f (lt "f" 2)])
      (check! 26 "sfPap"
              (fun (list x0)
                   (eval-in w (let-in (lt "a" 3) (pap-ir (lib "add2" #t) (u x0))
                                      (let-in (lt "r" 4)
                                              (con-ir (top-e m "SF") (u (lt "a" 3)))
                                              (use (lt "r" 4))))
                            (list 'case (u w)
                                  (list (list 'alt (list 'acon (top-e m "SF")) (list f)
                                              (apply-ir f (lit 3)))))))))
    ;; A polymorphic fun: the slot comes from the type arg.
    (check! 27 "polyPap"
            (fun (list x0)
                 (let-in (lt "a" 4) (con-ir ihash (u x0))
                         (let-in h1 (pap-ir (lib "constL" #t) (u (lt "a" 4)))
                                 (unbox-int (lt "w" 2) (ix "r" 3)
                                            (let-in (lt "a" 5) (con-ir ihash (lit 0))
                                                    (apply-ir h1 (u (lt "a" 5)))))))))))

;; useIO: two atoms, a call, though ioN's TYPE has one arrow then IO.
(check! "XCall: useIO is a call of ioN on n and void"
        (has-datum? (list-ref xcall-tops 7)
                    (call (list 'var (list 'e "main" "XLib" "ioN") 'lifted #t)
                          (u (ix "n" 0)) 'void)))

;; Own alias tops of imported names (S06.T01e): a call of incA calls
;; add2, a let of incA x is a pap value. cafA = cafF forces cafF. The
;; alias tops stay cafs.
(let* ([m "XCall"]
       [check! (lambda (i occ ev rhs)
                 (check-equal! (string-append "XCall: " occ)
                               (list 'top (top m occ ev) rhs)
                               (list-ref xcall-tops i)))]
       [lib (lambda (occ ev) (list 'var (list 'e "main" "XLib" occ) 'lifted ev))]
       [x0 (ix "x" 0)])
  (check! 28 "incA" #f (thunk (use (lib "add2" #t))))
  (check! 29 "useIncA" #t (fun (list x0) (call (lib "add2" #t) (u x0) (lit 1))))
  (check! 30 "letIncA" #t
          (fun (list x0) (let-in (lt "h" 1) (pap-ir (lib "add2" #t) (u x0))
                                 (apply-ir (lt "h" 1) (lit 2)))))
  (check! 31 "cafA" #f (thunk (tail-force (lib "cafF" #f) (lt "y" 0))))
  (check! 32 "useCafA" #t
          (fun (list x0)
               (eval-in (lt "w" 1)
                        (eval-in (lt "h" 3) (use (lib "cafF" #f))
                                 (let-in (lt "a" 4)
                                         (con-ir (ghc-e "GHC.Internal.Types" "I#") (u x0))
                                         (apply-ir (lt "h" 3) (u (lt "a" 4)))))
                        (eval-in (ix "r" 2) (use (lt "w" 1)) (use (ix "r" 2))))))
  (check-equal! "XCall: 33 tops" 33 (length xcall-tops)))

;; Against all-caf stubs the same calls stay applies, of forced vars.
(let ([tops (map ir->datum (ir:module-binds (lower-with-stubs xcall-v)))])
  (check-equal! "XCall with caf stubs: useAdd is an apply"
                (list 'top (top "XCall" "useAdd" #t)
                      (fun (list (ix "x" 0))
                           (eval-in (lt "h" 1)
                                    (use (list 'var (list 'e "main" "XLib" "add2")
                                               'lifted #f))
                                    (apply-ir (lt "h" 1) (u (ix "x" 0)) (lit 10)))))
                (car tops))
  ;; And letPapI's h is a thunk again.
  (check-equal! "XCall with caf stubs: letPapI's h is a thunk"
                (list 'top (top "XCall" "letPapI" #t)
                      (fun (list (ix "x" 0))
                           (let-in (lx "h" 1)
                                   (thunk (eval-in (lt "h" 2)
                                                   (use (list 'var
                                                              (list 'e "main" "XLib" "add2")
                                                              'lifted #f))
                                                   (apply-ir (lt "h" 2) (u (ix "x" 0)))))
                                   (eval-in (lt "h" 3) (use (lx "h" 1))
                                            (apply-ir (lt "h" 3) (lit 3))))))
                (list-ref tops 14))
  ;; And useIncA applies add2, a caf here: still not incA.
  (check-equal! "XCall with caf stubs: useIncA applies add2"
                (list 'top (top "XCall" "useIncA" #t)
                      (fun (list (ix "x" 0))
                           (eval-in (lt "h" 1)
                                    (use (list 'var (list 'e "main" "XLib" "add2")
                                               'lifted #f))
                                    (apply-ir (lt "h" 1) (u (ix "x" 0)) (lit 1)))))
                (list-ref tops 29)))

;; The Core-only iface of xcall is the IR one (D216: no imported
;; relaxation, so papTop stays a caf).
(ifaces-agree! "xcall" xcall-v xcall-m)
;; Top kinds are not changed by the pap values (S06.T01d): papTop is
;; still a caf, the new tops funs. Alias tops stay cafs (S06.T01e).
(check-equal! "xcall: the kinds of its iface"
              '(("argPap" fun 1) ("cafA" caf) ("cafLet" fun 1) ("getS" fun 1) ("incA" caf)
                ("letIncA" fun 1) ("letPapCon" fun 2)
                ("letPapI" fun 1) ("mkS" fun 1) ("pAlias" fun 1) ("pNoSpec" fun 1)
                ("pRecArg" fun 1) ("pRecUnl" fun 1) ("pSpec" fun 1) ("pairLet" fun 2)
                ("papAdd" fun 1) ("papPair" fun 2) ("papTop" caf) ("polyPap" fun 1)
                ("recPap" fun 1) ("satLet" fun 1) ("sfPap" fun 1)
                ("useAdd" fun 1) ("useAdder" fun 2) ("useCaf" fun 1) ("useCafA" fun 1)
                ("useIO" fun 1) ("useIncA" fun 1)
                ("useNospec" fun 1) ("useOne" fun 1) ("usePair" fun 2) ("useSt" fun 1)
                ("useUnit" fun 1))
              (map (lambda (b)
                     (cons (iface:binder-occ b)
                           (let ([k (ir->datum (iface:binder-kind b))])
                             (if (pair? k) k (list k)))))
                   (iface:iface-binders (ir->iface xcall-m 0 0))))

;;; static-forms.vcore: lowered after float-statics (Note [Static
;;; forms] in (vhc backend statics)).

(let* ([v (read-clean "tests/lower/static-forms.vcore")]
       [fv (let-values ([(fv origins) (float-statics v)]) fv)]
       [m (lower-with-stubs fv)]
       [tops (map ir->datum (ir:module-binds m))]
       [me (lambda (occ) (list 'e "main" "StaticForms" occ))]
       [sp (lambda (occ) (list 'e "ghc-internal" "GHC.Internal.StaticPtr" occ))]
       [unpack
        '(var (e "ghc-internal" "GHC.Internal.CString" "unpackCString#") lifted #f)]
       [i-hash (list 'e "ghc-internal" "GHC.Internal.Types" "I#")]
       [static-var (lambda (k)
                     (list 'var (me (string-append "$static:" (number->string k)))
                           'lifted #f))]
       [w64 (lambda (n) (list 'lit (list 'num 'word64 n)))])
  (check-equal! "static-forms: lowering without the float is an internal error"
                "makeStatic not floated: run float-statics first"
                (lower-message v))
  (check-equal! "static-forms: a bare makeStatic in lowering is an internal error"
                "makeStatic not floated: run float-statics first"
                (lower-message
                 (cf:vcore-with-binds
                  v (list (core:make-nonrec
                           (int-id (e-name "StaticForms" "bare"))
                           (core:make-var
                            (ghc "GHC.Internal.StaticPtr.Internal" "makeStatic")))))))
  (lints-clean! "static-forms" fv m)
  (idempotent! "static-forms" m)
  (ifaces-agree! "static-forms" fv m)
  (check-equal! "static-forms: the strings"
                (list (string->utf8 "main") (string->utf8 "StaticForms"))
                (ir:module-strings m))
  ;; The site: p1 is a CAF that forces $static:0.
  (check-equal! "static-forms: p1 forces $static:0"
                (list 'top (top "StaticForms" "p1" #f)
                      (thunk (eval-in (lt "y" 0) (list 'atom (list 'use (static-var 0)))
                                      (use (lt "y" 0)))))
                (list-ref tops 1))
  ;; The new top: a CAF that builds StaticPtr K1 K2 (StaticPtrInfo …)
  ;; val, the strings as thunks of unpackCString# (an imported caf
  ;; with the stubs: eval then apply).
  (let-values ([(k1 k2) (static-key "main" "StaticForms" 0)])
    (let* ([unpack-thunk (lambda (h k)
                           (thunk (eval-in h (list 'atom (list 'use unpack))
                                           (apply-ir h (list 'str k)))))]
           [tuple (list 'e "ghc-internal" "GHC.Internal.Tuple" "(,)")]
           [ptr (let-in (lt "r" 8)
                        (con-ir (sp "StaticPtr") (w64 k1) (w64 k2) (u (lt "a" 7))
                                (u (top "StaticForms" "val" #t)))
                        (use (lt "r" 8)))]
           [info (let-in (lt "a" 7)
                         (con-ir (sp "StaticPtrInfo") (u (lx "a" 1)) (u (lx "a" 3))
                                 (u (lt "a" 6)))
                         ptr)]
           [loc (let-in (lt "a" 4) (con-ir i-hash (lit 1))
                        (let-in (lt "a" 5) (con-ir i-hash (lit 2))
                                (let-in (lt "a" 6)
                                        (con-ir tuple (u (lt "a" 4)) (u (lt "a" 5)))
                                        info)))])
      (check-equal! "static-forms: $static:0"
                    (list 'top (static-var 0)
                          (thunk (let-in (lx "a" 1) (unpack-thunk (lt "h" 0) 0)
                                         (let-in (lx "a" 3) (unpack-thunk (lt "h" 2) 1)
                                                 loc))))
                    (list-ref tops 7))))
  ;; e a function: a fun value as the last field.
  (check! "static-forms: $static:1's e is a fun"
          (contains? (format "~s" (list-ref tops 8)) "(fun ((var (l \"y\" 1) lifted #f))"))
  ;; Every new top is a caf, in both ifaces, and each is a static entry.
  (check-equal! "static-forms: the new tops are cafs"
                (map (lambda (k) (cons (string-append "$static:" (number->string k)) 'caf))
                     (iota 8))
                (filter (lambda (p) (char=? (string-ref (car p) 0) #\$)) (iface-kinds fv)))
  (check-equal! "static-forms: the static entries"
                (map (lambda (k) (string-append "$static:" (number->string k))) (iota 8))
                (map iface:static-top (iface:iface-statics (ir->iface m 0 0)))))

;; static-scope.vcore: floated (closed local lets copied into the new
;; tops, sites under an alt and in a rec group), it lowers, lints and
;; its two ifaces agree.
(let* ([v (read-clean "tests/lower/static-scope.vcore")]
       [fv (let-values ([(fv origins) (float-statics v)]) fv)]
       [m (lower-with-stubs fv)])
  (lints-clean! "static-scope" fv m)
  (idempotent! "static-scope" m)
  (ifaces-agree! "static-scope" fv m))
