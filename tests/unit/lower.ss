;;; Tests for (vhc backend lower-env) and (vhc backend lower), in
;;; process: the env on tests/core/sexp/pass/exprs.vcore, and the
;;; lowering of the fixtures under tests/lower, compared as datums.
;;; Each fixture must read and lint clean first. Constructs that later
;;; tasks lower raise "unsupported until S03.T0N".
(import (chezscheme) (tests harness) (tests unit-util)
        (only (ychr var) compound? term-functor term-args)
        (vhc match)
        (vhc core read)
        (vhc core lint)
        (only (vhc core text) diag->line)
        (vhc backend lower-env)
        (vhc backend lower)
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
    (lower-vcore v)
    "no error"))

(define (e-name m occ) (core:make-e "main" m occ))
(define (ghc m occ) (core:make-e "ghc-internal" m occ))

(define int-ty (core:make-tcon (ghc "GHC.Internal.Types" "Int") '()))

;; A lifted id binder of type Int.
(define (int-id name) (core:make-id name int-ty core:lifted #f))

;;; The env, on exprs.vcore (a reader fixture: it does not lint, its
;;; externals are cut short)

(define exprs (read-ok "tests/core/sexp/pass/exprs.vcore"))
(define env (make-lower-env exprs))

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
    (unbind-local! env z)))

;;; Fixtures

;; The tops of a lowered fixture, as datums. Also checks that the
;; module has no strings and the fixture's decls as they are.
(define (lowered path)
  (let* ([v (read-clean path)]
         [m (lower-vcore v)])
    (check-equal! (string-append path ": strings") '() (ir:module-strings m))
    (check-equal! (string-append path ": decls")
                  (ir->datum (cf:vcore-decls v)) (ir->datum (ir:module-decls m)))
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

(let ([m (lower-vcore (read-clean "tests/lower/tail.vcore"))])
  (check-equal! "module header" '("main" "Tail" 1 ())
                (list (ir:module-unit m) (ir:module-module m) (ir:module-level m)
                      (ir:module-exports m))))

(let ([decls (lowered "tests/lower/decls.vcore")])
  (check-equal! "decls: one top" 1 (length decls)))

;;; Unsupported until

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

(define (unsupported! name task msg)
  (check! (string-append name ": " msg)
          (starts-with? msg (string-append "unsupported until S03." task ":"))))

(unsupported! "plus (a case)" "T01c"
              (lower-message (with-binds (list (entry-of "plus")))))
(unsupported! "app" "T01b"
              (lam-message (core:make-app (core:make-var (e-name "Exprs" "plus"))
                                          (list x-var x-var))))
(unsupported! "worker app" "T01b"
              (lam-message (core:make-app (ghc-var "GHC.Internal.Types" "I#")
                                          (list (core:make-lit
                                                 (core:make-num core:int 1))))))
(unsupported! "nullary worker use" "T01b" (lam-message (ghc-var "GHC.Internal.Types" "I#")))
;; (##): a worker extid with no con in the tables.
(let* ([name (ghc "GHC.Internal.Types" "(##)")]
       [x (core:make-extid name int-ty (core:make-tuple '()) core:worker)]
       [v (cf:vcore-with-extids exprs (cons x (cf:vcore-extids exprs)))])
  (unsupported! "worker with no con" "T04"
                (lower-message
                 (cf:vcore-with-binds
                  v (list (lam-top (core:make-var name) core:lifted))))))
(unsupported! "let" "T01c"
              (lam-message (core:make-let
                            (core:make-nonrec (int-id (core:make-l "y" 1))
                                              x-var)
                            x-var)))
(unsupported! "case" "T01c"
              (lam-message (core:make-case x-var
                                           (int-id (core:make-l "w" 1))
                                           int-ty '())))
(unsupported! "primop use" "T03" (lam-message (ghc-var "GHC.Internal.Prim" "+#")))
(unsupported! "primop app" "T03"
              (lam-message (core:make-app (ghc-var "GHC.Internal.Prim" "+#")
                                          (list x-var x-var))))
(unsupported! "Prim id" "T03" (lam-message (ghc-var "GHC.Internal.Prim" "realWorld#")))
(unsupported! "fcall" "T03"
              (lower-message (with-binds (list (entry-of "sinD")))))
(unsupported! "string literal" "T06"
              (lam-message (core:make-lit (core:make-string (string->utf8 "hi")))))
(unsupported! "label literal" "T03"
              (lam-message (core:make-lit (core:make-label "foo" core:isfunction))))
(unsupported! "bignat literal" "T06" (lam-message (core:make-lit (core:make-bignat 5))))
(unsupported! "tuple binder" "T04"
              (lower-message
               (with-binds (list (lam-top x-var (core:make-tuple (list core:int)))))))
(unsupported! "non-lambda top" "T01c"
              (lower-message (with-binds (list (entry-of "seven")))))
(unsupported! "rec with a non-lambda" "T06"
              (lower-message
               (with-binds
                (list (core:make-rec
                       (list (core:make-def (int-id (e-name "Exprs" "t"))
                                            (core:make-var (e-name "Exprs" "t")))))))))
(unsupported! "spin (a local rec)" "T01c"
              (lower-message (with-binds (list (entry-of "spin")))))
