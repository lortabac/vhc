;;; Tests for (vhc backend ir-lint): hand-built IR, one bad shape per
;;; rule, with the exact messages. The env is golden Decls's: it has
;;; I#, Maybe, List, strict fields, a newtype and a unary class. The
;;; lowered corpus is linted by tests/unit/lower.ss.
(import (chezscheme) (tests harness) (tests iface-stubs)
        (vhc core read)
        (only (vhc core text) diag->line)
        (vhc backend ir-lint)
        (only (vhc backend ir-print) print-ir-top)
        (only (vhc core print) print-fragment)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types iface) iface:)
        (prefix (ychr ground-types ir) ir:))

;;; Helpers

(define v
  (let-values ([(v diags) (read-core-file "tests/core/golden/main/Decls.vcore")])
    (check-equal! "Decls: reads" '() (map diag->line diags))
    (unless v (error 'ir-lint "Decls does not read"))
    v))
(define env (lint-env-with-stubs v))

(define (e-name occ) (core:make-e "main" "Decls" occ))
(define (ghc m occ) (core:make-e "ghc-internal" m occ))
(define (lvar occ n rep ev) (ir:make-var (core:make-l occ n) rep ev))
;; Lifted and lazy, lifted and evaluated, int.
(define (lz occ n) (lvar occ n core:lifted #f))
(define (le occ n) (lvar occ n core:lifted #t))
(define (iv occ n) (lvar occ n core:int #t))

(define plus (ir:make-var (e-name "plus") core:lifted #t))
(define (module-of tops strings)
  (ir:make-module "main" "Decls" 1 '() '() tops strings '() '()))
(define (top-messages tops strings)
  (map lint-problem-message (lint-ir env (module-of tops strings))))
;; The messages for the module of one top, plus = rhs.
(define (problems rhs) (top-messages (list (ir:make-top plus rhs)) '()))

(define xv (lz "x" 0))
(define xv-ev (le "x" 0))
(define yv (le "y" 1))
;; An evaluated var, bound by in-fun.
(define ev (le "v" 9))
(define vd (ir:make-atom ir:void))
(define u ir:make-use)
(define (use x) (ir:make-atom (u x)))
(define (lit-int n) (ir:make-lit (core:make-num core:int n)))
(define (lit-word n) (ir:make-lit (core:make-num core:word n)))
(define (fun ps body) (ir:make-fun ps body #f))
(define let-in ir:make-let)
(define (con name . as) (ir:make-con name as))

;; plus = fun (x) (eval v = x in body).
(define (in-fun body)
  (problems (fun (list xv) (ir:make-eval ev (use xv) body))))
;; plus = fun (x) body.
(define (in-x body) (problems (fun (list xv) body)))

(define nothing (ghc "GHC.Internal.Maybe" "Nothing"))
(define just (ghc "GHC.Internal.Maybe" "Just"))
(define i-hash (ghc "GHC.Internal.Types" "I#"))
(define alt ir:make-alt)
(define acon core:make-acon)
(define (case-ev . alts) (ir:make-case (u ev) alts))

;;; Scope, flags and joins

(check-equal! "ir lint: fine" '() (in-x (ir:make-eval yv (use xv) (use yv))))
(check-equal! "ir lint: unbound" '("not in scope") (in-x (use yv)))
(check-equal! "ir lint: not the binding's record" '("not the binding's record")
              (in-x (use xv-ev)))
(check-equal! "ir lint: tail atom" '("tail atom may be a thunk") (in-x (use xv)))
(check-equal! "ir lint: apply" '("apply of a fn not evaluated")
              (in-x (ir:make-apply xv (list ir:void))))
(check-equal! "ir lint: a let is not in scope in its rhs" '("not in scope")
              (in-x (let-in yv (fun (list (lz "p" 2)) (use yv)) (use yv))))
(check-equal! "ir lint: evaluated flags"
              '("unlifted var not evaluated" "wrong evaluated flag"
                "wrong evaluated flag")
              (problems (fun (list (lvar "n" 5 core:int #f))
                             (let-in xv (con nothing)
                                     (let-in yv (ir:make-thunk vd) vd)))))
(check-equal! "ir lint: call arg count" '("call arg count")
              (in-x (ir:make-call plus '())))
(check-equal! "ir lint: con arg count" '("con arg count")
              (in-x (let-in yv (con i-hash) (use yv))))
(check-equal! "ir lint: bound twice" '("bound twice") (problems (fun (list xv xv) vd)))
(check-equal! "ir lint: case of a thunk" '("case of an atom that may be a thunk")
              (in-x (ir:make-case (u xv) '())))
(check-equal! "ir lint: alt binder count" '("alt binder count")
              (in-fun (case-ev (alt (acon (ghc "GHC.Internal.Types" ":")) '() vd))))
(check-equal! "ir lint: letrec flag" '("wrong evaluated flag")
              (in-x (ir:make-letrec
                     (list (ir:make-bind (lz "g" 1) (fun (list (lz "p" 2)) vd)))
                     vd)))
(check-equal! "ir lint: thunk top flag" '("wrong evaluated flag")
              (problems (ir:make-thunk vd)))

;; Joins (ir.chr Note [Join scope]).
(let* ([k (core:make-l "k" 2)]
       [z (lz "z" 3)]
       [z2 (lz "z" 6)]
       [jmp (lambda as (ir:make-jump k as))]
       [join-k (lambda (body) (ir:make-join k (list z) vd body))])
  (check-equal! "ir lint: join and jump" '() (in-fun (join-k (jmp ir:void))))
  (check-equal! "ir lint: joinrec" '()
                (in-fun (ir:make-joinrec (list (ir:make-jbind k (list z) (jmp (u z))))
                                         (jmp ir:void))))
  (check-equal! "ir lint: jump with no join" '("jump to a label not in scope")
                (in-fun (jmp ir:void)))
  (check-equal! "ir lint: jump arg count" '("jump arg count") (in-fun (join-k (jmp))))
  (check-equal! "ir lint: jump arg rep" '("arg rep") (in-fun (join-k (jmp (lit-int 1)))))
  (check-equal! "ir lint: a join's label is not in its own rhs"
                '("jump to a label not in scope")
                (in-fun (ir:make-join k (list z) (jmp ir:void) (jmp ir:void))))
  (check-equal! "ir lint: jump inside a thunk" '("jump to a label not in scope")
                (in-fun (join-k (let-in (lz "w" 4) (ir:make-thunk (jmp ir:void)) vd))))
  (check-equal! "ir lint: jump inside a fun" '("jump to a label not in scope")
                (in-fun (join-k (let-in yv (fun (list (lz "p" 5)) (jmp ir:void)) vd))))
  (check-equal! "ir lint: jump in an eval rhs" '("jump to a label not in scope")
                (in-fun (join-k (ir:make-eval yv (jmp ir:void) vd))))
  (check-equal! "ir lint: jump in a let-values rhs" '("jump to a label not in scope")
                (in-fun (join-k (ir:make-let-values '() (jmp ir:void) vd))))
  (check-equal! "ir lint: a join label already in scope" '("label already in scope")
                (in-fun (join-k (ir:make-join k (list z2) vd (jmp ir:void)))))
  (check-equal! "ir lint: a joinrec label twice" '("label already in scope")
                (in-fun (ir:make-joinrec (list (ir:make-jbind k (list z) vd)
                                               (ir:make-jbind k (list z2) vd))
                                         vd)))
  ;; IR-S4: labels are in the binders' serial space.
  (check-equal! "ir lint: a label in its own rhs again" '("bound twice")
                (in-fun (ir:make-join k (list z)
                                      (ir:make-join k (list z2) vd (jmp ir:void))
                                      (jmp ir:void))))
  (check-equal! "ir lint: a label with a var's serial" '("bound twice")
                (in-fun (ir:make-join (core:make-l "x" 0) '() vd
                                      (ir:make-jump (core:make-l "x" 0) '()))))
  (check-equal! "ir lint: a label with a let's serial" '("bound twice")
                (in-fun (let-in (lz "w" 2) (ir:make-thunk vd) (join-k (jmp ir:void)))))
  (check-equal! "ir lint: a joinrec label with a param's serial" '("bound twice")
                (in-fun (ir:make-joinrec (list (ir:make-jbind k (list z) vd)
                                               (ir:make-jbind (core:make-l "z" 3)
                                                              '() vd))
                                         vd)))
  (check-equal! "ir lint: local call arg count" '("call arg count")
                (in-fun (let-in yv (fun (list z) vd) (ir:make-call yv '()))))
  (check-equal! "ir lint: jump in an alt" '()
                (in-fun (join-k (case-ev (alt core:default '() (jmp ir:void))))))
  (check-equal! "ir lint: join params are bound" '()
                (in-fun (ir:make-join k (list z) (ir:make-eval yv (use z) (use yv))
                                      (jmp ir:void))))
  (check-equal! "ir lint: a join param is lazy" '("wrong evaluated flag")
                (in-fun (ir:make-join k (list (le "z" 3)) vd (jmp ir:void)))))

;; known_calls.
(let* ([f (le "f" 2)]
       [p (lz "p" 3)]
       [value-use '("known_calls fun used as a value")]
       [in-let (lambda (body) (in-fun (let-in f (ir:make-fun (list p) vd #t) body)))])
  (check-equal! "ir lint: a known_calls fun called" '()
                (in-let (ir:make-call f (list ir:void))))
  (check-equal! "ir lint: apply of a known_calls fun" value-use
                (in-let (ir:make-apply f (list ir:void))))
  (check-equal! "ir lint: a known_calls fun as an arg" value-use
                (in-let (ir:make-call f (list (u f)))))
  (check-equal! "ir lint: a pap of a known_calls fun" value-use
                (in-fun (let-in f (ir:make-fun (list p (lz "q" 4)) vd #t)
                                (let-in yv (ir:make-pap f (list ir:void)) (use yv)))))
  (check-equal! "ir lint: known_calls on a top" '("known_calls on a top")
                (problems (ir:make-fun (list xv) vd #t))))

;; Strings: the module has none, unless said.
(let ([sv (ir:make-var (e-name "s") core:addr #t)]
      [a (list (string->utf8 "a"))]
      [str0 (ir:make-atom (ir:make-str 0))])
  (check-equal! "ir lint: str index out of range" '("string index out of range")
                (in-x str0))
  (check-equal! "ir lint: string top index out of range" '("string index out of range")
                (top-messages (list (ir:make-top sv (ir:make-string 0))) '()))
  (check-equal! "ir lint: string top in range" '()
                (top-messages (list (ir:make-top sv (ir:make-string 0))) a))
  (check-equal! "ir lint: string rhs in a let" '("string rhs not in a top")
                (in-x (let-in (lvar "s" 1 core:addr #t) (ir:make-string 0) vd)))
  (check-equal! "ir lint: str in range" '()
                (top-messages (list (ir:make-top plus (fun (list xv) str0))) a)))

;;; Scope

(let ([num-int (ghc "GHC.Internal.Num" "$fNumInt")]
      [just-of (lambda (a) (let-in yv (con just a) (use yv)))])
  (check-equal! "ir lint: a worker as a value" '("worker or primop used as a value")
                (in-fun (just-of (u (ir:make-var i-hash core:lifted #f)))))
  (check-equal! "ir lint: an extid's record" '()
                (in-fun (just-of (u (ir:make-var num-int core:lifted #f)))))
  (check-equal! "ir lint: an extid with a wrong record" '("not the binding's record")
                (in-fun (just-of (u (ir:make-var num-int core:lifted #t)))))
  (check-equal! "ir lint: an own top" '() (in-fun (just-of (u plus))))
  (check-equal! "ir lint: an unknown e name" '("not in scope")
                (in-fun (just-of (u (ir:make-var (e-name "nope") core:lifted #t))))))
(check-equal! "ir lint: bound twice on two paths" '("bound twice")
              (in-fun (case-ev (alt (acon nothing) '() (ir:make-eval yv (use ev) vd))
                               (alt (acon just) (list (lz "z" 7))
                                    (ir:make-eval yv (use ev) vd)))))
(check-equal! "ir lint: an e name as a local" '("local binder with an e name")
              (problems (fun (list (ir:make-var (e-name "q") core:lifted #f)) vd)))
(let ([con-top (lambda (x) (ir:make-top x (con nothing)))]
      [top-var (lambda (m occ) (ir:make-var (core:make-e "main" m occ) core:lifted #t))])
  (check-equal! "ir lint: top bound twice" '("top bound twice")
                (top-messages (list (con-top plus) (con-top plus)) '()))
  (check-equal! "ir lint: top of another module" '("top of another module")
                (top-messages (list (con-top (top-var "Other" "x"))) '()))
  (check-equal! "ir lint: the root main" '()
                (top-messages (list (con-top (top-var ":Main" "main"))) '()))
  (check-equal! "ir lint: a :Main.main not in unit main" '("top of another module")
                (top-messages
                 (list (con-top (ir:make-var (core:make-e "other" ":Main" "main")
                                             core:lifted #t)))
                 '()))
  (check-equal! "ir lint: an l name top" '("top with an l name")
                (top-messages (list (con-top (le "t" 0))) '())))

;; A module of another unit (as cabal gives an exe): GHC's root main
;; is still main::Main.main (rOOT_MAIN). The env is other-unit's.
(let* ([unit "hello-0.1-inplace-hello"]
       [v2 (let-values ([(v diags)
                         (read-core-file "tests/run/core/main/other-unit/main.vcore")])
             (check-equal! "other-unit: reads" '() (map diag->line diags))
             (unless v (error 'ir-lint "other-unit does not read"))
             v)]
       [env2 (lint-env-with-stubs v2)]
       [unit-con (ghc "GHC.Internal.Tuple" "()")]
       [messages (lambda (u)
                   (let ([t (ir:make-top (ir:make-var (core:make-e u ":Main" "main")
                                                      core:lifted #t)
                                         (con unit-con))])
                     (map lint-problem-message
                          (lint-ir env2 (ir:make-module unit "Main" 1 '() '() (list t)
                                                        '() '() '())))))])
  (check-equal! "ir lint: the root main in a module of another unit" '() (messages "main"))
  (check-equal! "ir lint: U::Main.main in a module of unit U" '("top of another module")
                (messages unit)))

;;; Reps

(check-equal! "ir lint: tuple var" '("tuple or sum var")
              (problems (fun (list (lvar "p" 0 (core:make-tuple (list core:int)) #t))
                             vd)))
(check-equal! "ir lint: sum var" '("tuple or sum var")
              (problems (fun (list (lvar "p" 0 (core:make-sum (list core:word)) #t)) vd)))
(check-equal! "ir lint: an unlifted thunk binder" '("binder rep")
              (in-fun (let-in (iv "n" 1) (ir:make-thunk vd) vd)))
(check-equal! "ir lint: an unlifted con binder" '()
              (in-fun (let-in (lvar "n" 1 core:unlifted #t) (con nothing) vd)))
(check-equal! "ir lint: an int con binder" '("binder rep")
              (in-fun (let-in (iv "n" 1) (con nothing) vd)))
(check-equal! "ir lint: an unlifted letrec binder" '("binder rep")
              (in-fun (ir:make-letrec
                       (list (ir:make-bind (lvar "n" 1 core:unlifted #t) (con nothing)))
                       vd)))
(check-equal! "ir lint: non-lifted top" '("non-lifted top")
              (top-messages (list (ir:make-top (ir:make-var (e-name "n") core:int #t)
                                               (con nothing)))
                            '()))
(check-equal! "ir lint: string top not addr" '("string top not addr")
              (top-messages (list (ir:make-top plus (ir:make-string 0)))
                            (list (string->utf8 "a"))))
(check-equal! "ir lint: call arg rep" '("arg rep")
              (in-fun (ir:make-call plus (list (lit-int 1)))))
(check-equal! "ir lint: void fills a lifted param" '()
              (in-fun (ir:make-call plus (list ir:void))))
(check-equal! "ir lint: con arg rep" '("arg rep")
              (in-fun (let-in yv (con i-hash (u ev)) vd)))
(check-equal! "ir lint: void fills no int field" '("arg rep")
              (in-fun (let-in yv (con i-hash ir:void) vd)))
(check-equal! "ir lint: an eval of an atom changes the rep" '()
              (in-fun (ir:make-eval (iv "n" 1) (use ev) vd)))

;;; Evaluated flags

(let ([no-unp (e-name "NoUnp")]
      [maybe-u (e-name "MaybeU")]
      [n (iv "n" 2)])
  (check-equal! "ir lint: a strict field binder" '()
                (in-fun (case-ev (alt (acon no-unp) (list (le "a" 1) n) vd))))
  (check-equal! "ir lint: a strict field binder not evaluated" '("wrong evaluated flag")
                (in-fun (case-ev (alt (acon no-unp) (list (lz "a" 1) n) vd))))
  (check-equal! "ir lint: a lazy field binder evaluated" '("wrong evaluated flag")
                (in-fun (case-ev (alt (acon just) (list (le "a" 1)) vd))))
  (check-equal! "ir lint: a sum leaf under a strict field is lazy"
                '("wrong evaluated flag")
                (in-fun (case-ev (alt (acon maybe-u)
                                      (list (lvar "t" 1 core:word #t) (le "a" 2))
                                      vd))))
  (check-equal! "ir lint: a let-values binder is lazy" '("wrong evaluated flag")
                (in-fun (ir:make-let-values (list (le "a" 1))
                                            (ir:make-values (list (u ev)))
                                            vd)))
  (check-equal! "ir lint: an eval binder is evaluated" '("wrong evaluated flag")
                (in-fun (ir:make-eval (lz "a" 1) (use ev) vd)))
  (check-equal! "ir lint: a fun param is lazy" '("wrong evaluated flag")
                (problems (fun (list xv-ev) vd)))
  (check-equal! "ir lint: strict field not a value" '("strict field not a value")
                (in-fun (let-in yv (con no-unp (u xv) (lit-int 1)) vd)))
  (check-equal! "ir lint: a strict field of an evaluated var" '()
                (in-fun (let-in yv (con no-unp (u ev) (lit-int 1)) vd)))
  (check-equal! "ir lint: a sum leaf may be a thunk" '()
                (in-fun (let-in yv (con maybe-u (lit-word 1) (u xv)) vd))))

;;; Calls

(check-equal! "ir lint: call of no known fun" '("call of no known fun")
              (in-fun (ir:make-call xv (list ir:void))))
(check-equal! "ir lint: call of a unary class op" '("call of a unary class op")
              (let* ([d (lz "d" 0)]
                     [y (le "y" 1)]
                     [op (ir:make-var (e-name "u") core:lifted #t)])
                (top-messages
                 (list (ir:make-top op (fun (list d) (ir:make-eval y (use d) (use y))))
                       (ir:make-top plus (fun (list xv) (ir:make-call op (list (u xv))))))
                 '())))
(check-equal! "ir lint: apply of a non-lifted fn" '("apply of a non-lifted fn")
              (let ([n (iv "n" 0)])
                (problems (fun (list n) (ir:make-apply n (list ir:void))))))
(check-equal! "ir lint: apply with no args" '("apply with no args")
              (in-fun (ir:make-apply ev '())))
(check-equal! "ir lint: pap of no known fun" '("pap of no known fun")
              (in-fun (let-in yv (ir:make-pap ev (list ir:void)) vd)))
(check-equal! "ir lint: pap arg count" '("pap arg count")
              (in-fun (let-in yv (ir:make-pap plus (list ir:void)) vd)))
(let* ([g (le "g" 6)]
       [pap-of (lambda (a)
                 (in-fun (let-in g (fun (list (lz "p" 2) (iv "q" 3)) vd)
                                 (let-in yv (ir:make-pap g (list a)) vd))))])
  (check-equal! "ir lint: a pap" '() (pap-of (u ev)))
  (check-equal! "ir lint: pap arg rep" '("arg rep") (pap-of (lit-int 1))))
(check-equal! "ir lint: fun with no params" '("fun with no params")
              (in-fun (let-in yv (fun '() vd) vd)))

;; Imported funs (S04.T06c): the kinds come from the imports. Here
;; GHC.Internal.Num's iface says + is fun 3 and $fNumInt a caf.
(let* ([num (find (lambda (x) (string=? (iface:iface-module x) "GHC.Internal.Num"))
                  (stub-ifaces (list v)))]
       [num2 (iface:iface-with-binders
              num
              (list (iface:make-binder "$fNumInt" iface:caf core:lifted #t)
                    (iface:make-binder "+" (iface:make-fun 3) core:lifted #t)))]
       [env2 (vcore->lint-env v (stub-imports-with v (list num2)))]
       ;; in-fun against env2.
       [in-fun2 (lambda (body)
                  (let ([t (ir:make-top plus
                                        (fun (list xv) (ir:make-eval ev (use xv) body)))])
                    (map lint-problem-message (lint-ir env2 (module-of (list t) '())))))]
       [num-var (lambda (occ ev?)
                  (ir:make-var (ghc "GHC.Internal.Num" occ) core:lifted ev?))]
       [op (lambda (ev?) (num-var "+" ev?))]
       [dict (lambda (ev?) (num-var "$fNumInt" ev?))])
  (check-equal! "ir lint: a call of an imported fun 3" '()
                (in-fun2 (ir:make-call (op #t) (list ir:void (u ev) (u ev)))))
  (check-equal! "ir lint: imported call arg count" '("call arg count")
                (in-fun2 (ir:make-call (op #t) (list (u ev) (u ev)))))
  (check-equal! "ir lint: a pap of an imported fun" '()
                (in-fun2 (let-in yv (ir:make-pap (op #t) (list (u ev) (u ev))) vd)))
  (check-equal! "ir lint: imported pap arg count" '("pap arg count")
                (in-fun2 (let-in yv (ir:make-pap (op #t) (list ir:void (u ev) (u ev)))
                                 vd)))
  (check-equal! "ir lint: an imported fun's var is evaluated"
                '("not the binding's record")
                (in-fun2 (ir:make-call (op #f) (list ir:void (u ev) (u ev)))))
  (check-equal! "ir lint: an imported caf's var is not" '("not the binding's record")
                (in-fun2 (ir:make-apply (dict #t) (list (u ev)))))
  (check-equal! "ir lint: a caf is no known fun" '("call of no known fun")
                (in-fun2 (ir:make-call (dict #f) (list (u ev)))))
  (check-equal! "ir lint: with caf stubs, + is no known fun" '("call of no known fun")
                (in-fun (ir:make-call (op #f) (list ir:void (u ev) (u ev))))))
(check-equal! "ir lint: top fun with no params" '("fun with no params")
              (problems (fun '() vd)))

;;; prim

(let* ([n (iv "n" 1)]
       [m (iv "m" 2)]
       [plus-hash (lambda (as effect) (ir:make-prim (ir:make-primop "+#") as effect #f))]
       [ints (list (u n) (u m))]
       [with-ints (lambda (body)
                    (in-fun (ir:make-eval
                             n (ir:make-atom (lit-int 1))
                             (ir:make-eval m (ir:make-atom (lit-int 2)) body))))]
       [sin-op (lambda (conv target)
                 (ir:make-foreign conv core:unsafe target (list core:double core:zero)
                                  (core:make-tuple (list core:zero core:double))))]
       [static-sin (core:make-static "sin" #t)]
       [d (lvar "d" 3 core:double #t)]
       [with-d (lambda (body)
                 (in-fun (ir:make-eval d (ir:make-atom
                                          (ir:make-lit (core:make-num core:double 1)))
                                       body)))]
       [fcall (lambda (op as effect) (ir:make-prim op as effect #t))]
       [sin-call (lambda (conv target effect)
                   (with-d (fcall (sin-op conv target) (list (u d) ir:void) effect)))]
       [rwe ir:read_write_effect])
  (check-equal! "ir lint: a primop" '() (with-ints (plus-hash ints ir:no_effect)))
  (check-equal! "ir lint: primop not in the table" '("primop not in the table")
                (with-ints (ir:make-prim (ir:make-primop "seq") ints ir:no_effect #f)))
  (check-equal! "ir lint: tagToEnum# in a prim" '("tagToEnum# in a prim")
                (with-ints (ir:make-prim (ir:make-primop "tagToEnum#") (list (u n))
                                         ir:can_fail #f)))
  (check-equal! "ir lint: prim arg count" '("prim arg count")
                (with-ints (plus-hash (list (u n)) ir:no_effect)))
  (check-equal! "ir lint: prim attributes" '("prim attributes")
                (with-ints (plus-hash ints ir:can_fail)))
  (check-equal! "ir lint: prim arg rep" '("arg rep")
                (with-ints (plus-hash (list (u n) (u ev)) ir:no_effect)))
  (check-equal! "ir lint: let-values of a primop" '("let-values count")
                (with-ints (ir:make-let-values (list (iv "a" 4) (iv "b" 5))
                                               (plus-hash ints ir:no_effect)
                                               vd)))
  (check-equal! "ir lint: a foreign call" '() (sin-call core:ccall static-sin rwe))
  (check-equal! "ir lint: a static primcall" '() (sin-call core:primcall static-sin rwe))
  (check-equal! "ir lint: dynamic address, a double first" '("dynamic address")
                (sin-call core:ccall core:dynamic rwe))
  (let* ([a (lvar "a" 6 core:addr #t)]
         [dyn-op (lambda (conv args)
                   (ir:make-foreign conv core:safe core:dynamic args
                                    (core:make-tuple (list core:zero core:double))))]
         [with-a (lambda (body)
                   (with-d (ir:make-eval a (ir:make-atom (ir:make-lit core:nulladdr))
                                         body)))]
         [dyn-call (lambda (conv)
                     (with-a (fcall (dyn-op conv (list core:addr core:double core:zero))
                                    (list (u a) (u d) ir:void)
                                    rwe)))])
    (check-equal! "ir lint: a dynamic ccall" '() (dyn-call core:ccall))
    (check-equal! "ir lint: foreign target, dynamic primcall" '("foreign target")
                  (dyn-call core:primcall))
    (check-equal! "ir lint: foreign target, dynamic capi" '("foreign target")
                  (dyn-call core:capi))
    (check-equal! "ir lint: dynamic address, no args" '("dynamic address")
                  (in-fun (fcall (dyn-op core:ccall '()) '() rwe)))
    (check-equal! "ir lint: dynamic address, a zero first" '("dynamic address")
                  (with-a (fcall (dyn-op core:ccall
                                         (list core:zero core:addr core:double))
                                 (list ir:void (u a) (u d))
                                 rwe))))
  (check-equal! "ir lint: foreign target, capi" '("foreign target")
                (sin-call core:capi static-sin rwe))
  (check-equal! "ir lint: foreign target, a value" '("foreign target")
                (sin-call core:ccall (core:make-static "errno" #f) rwe))
  (check-equal! "ir lint: foreign attributes" '("prim attributes")
                (sin-call core:ccall static-sin ir:no_effect))
  (check-equal! "ir lint: foreign arg count" '("foreign arg count")
                (in-fun (fcall (sin-op core:ccall static-sin) (list ir:void) rwe)))
  (check-equal! "ir lint: foreign arg rep" '("arg rep")
                (in-fun (fcall (sin-op core:ccall static-sin) (list (u ev) ir:void) rwe)))
  (check-equal! "ir lint: let-values of a foreign call" '()
                (with-d (ir:make-let-values
                         (list (lvar "s" 4 core:zero #t) (lvar "r" 5 core:double #t))
                         (fcall (sin-op core:ccall static-sin) (list (u d) ir:void) rwe)
                         vd)))
  (check-equal! "ir lint: let-values count of a foreign call" '("let-values count")
                (with-d (ir:make-let-values
                         (list (lvar "r" 5 core:double #t))
                         (fcall (sin-op core:ccall static-sin) (list (u d) ir:void) rwe)
                         vd))))

;;; capi stubs (IR-P8) and entries (IR-M1)

(let* ([entry ir:make-capi_entry]
       [tan-entry (entry "tan" "math.h" #t (list core:double) core:double)]
       [d (lvar "d" 3 core:double #t)]
       ;; plus = fun (x) (eval v = x in eval d = 1.0 in LABEL d void),
       ;; with the module's entries capis
       [run (lambda (capis label)
              (let* ([op (ir:make-foreign core:ccall core:unsafe
                                          (core:make-static label #t)
                                          (list core:double core:zero)
                                          (core:make-tuple (list core:zero core:double)))]
                     [body (ir:make-eval
                            d (ir:make-atom (ir:make-lit (core:make-num core:double 1)))
                            (ir:make-prim op (list (u d) ir:void)
                                          ir:read_write_effect #t))]
                     [rhs (fun (list xv) (ir:make-eval ev (use xv) body))])
                (lint-ir env (ir:make-module "main" "Decls" 1 '() '()
                                             (list (ir:make-top plus rhs))
                                             '() capis '()))))]
       [msgs (lambda (capis label) (map lint-problem-message (run capis label)))]
       [stub0 "vhc_capi_main_Decls_0"]
       ;; tan-entry first, then x: the problems of x
       [second (lambda (x) (msgs (list tan-entry x) stub0))])
  (check-equal! "ir lint: a capi stub call" '() (msgs (list tan-entry) stub0))
  (check-equal! "ir lint: a plain ccall is no stub call" '()
                (msgs (list tan-entry) "sin"))
  (check-equal! "ir lint: capi stub K out of range" '("capi stub not in the module")
                (msgs (list tan-entry) "vhc_capi_main_Decls_1"))
  (check-equal! "ir lint: capi stub of another module" '("capi stub not in the module")
                (msgs (list tan-entry) "vhc_capi_main_Other_0"))
  (check-equal! "ir lint: capi stub signature" '("capi stub signature")
                (msgs (list (entry "tan" "math.h" #t (list core:float) core:double))
                      stub0))
  (check-equal! "ir lint: capi stub result" '("capi stub signature")
                (msgs (list (entry "tan" "math.h" #t (list core:double) #f)) stub0))
  (check-equal! "ir lint: an unused capi entry" '()
                (second (entry "sync" #f #t '() #f)))
  (check-equal! "ir lint: capi value with args" '("capi value with args")
                (second (entry "SEEK_END" "stdio.h" #f (list core:int) core:int)))
  (check-equal! "ir lint: capi label" '("capi label")
                (second (entry "1x" "stdio.h" #t '() #f)))
  (check-equal! "ir lint: capi header" '("capi header")
                (second (entry "x" "a\"b.h" #t '() #f)))
  (check-equal! "ir lint: capi empty header" '("capi header")
                (second (entry "x" "" #t '() #f)))
  (check-equal! "ir lint: capi lifted arg" '("capi rep")
                (second (entry "x" "h.h" #t (list core:lifted) #f)))
  (check-equal! "ir lint: capi unlifted result" '("capi rep")
                (second (entry "x" "h.h" #t (list core:unlifted) core:unlifted)))
  (check-equal! "ir lint: capi entry twice" '("capi entry twice")
                (second tan-entry))
  (check-equal! "ir lint: a capi entry problem's text"
                (list (string-append "IR lint: capi 1: capi entry twice:"
                                     " (capi 1 \"tan\" \"math.h\" #t (double) double)"))
                (map lint-problem->string (run (list tan-entry tan-entry) stub0))))

;;; Foreign exports (IR-M2)

;; plus = fun (x) (eval y = x in y), with the module's foreign
;; exports xs.
(let* ([rhs (fun (list xv) (ir:make-eval yv (use xv) (use yv)))]
       [run (lambda (xs)
              (lint-ir env (ir:make-module "main" "Decls" 1 '() '()
                                           (list (ir:make-top plus rhs)) '() '() xs)))]
       [msgs (lambda (xs) (map lint-problem-message (run xs)))]
       [c-rep ir:make-c_rep]
       [entry (lambda (cname args res bndr)
                (ir:make-fexport_entry cname args res #t bndr))]
       [ok (entry "foo" (list (c-rep core:int) ir:c_bool) (c-rep core:int32) plus)])
  (check-equal! "ir lint: a foreign export" '() (msgs (list ok)))
  (check-equal! "ir lint: a foreign export of every rep" '()
                (msgs (list (entry "foo"
                                   (map c-rep (list core:int core:int8 core:int16
                                                    core:int32 core:int64 core:word
                                                    core:word8 core:word16 core:word32
                                                    core:word64 core:addr core:float
                                                    core:double))
                                   #f plus))))
  (check-equal! "ir lint: fexport name" '("fexport name")
                (msgs (list (entry "a.b" '() #f plus))))
  (check-equal! "ir lint: fexport name with the vhc_capi_ prefix" '("fexport name")
                (msgs (list (entry "vhc_capi_x" '() #f plus))))
  (check-equal! "ir lint: fexport name with the vhc_export_ prefix" '("fexport name")
                (msgs (list (entry "vhc_export_main_Decls_0" '() #f plus))))
  (check-equal! "ir lint: fexport lifted arg" '("fexport rep")
                (msgs (list (entry "foo" (list (c-rep core:lifted)) #f plus))))
  (check-equal! "ir lint: fexport unlifted result" '("fexport rep")
                (msgs (list (entry "foo" '() (c-rep core:unlifted) plus))))
  (check-equal! "ir lint: fexport zero arg" '("fexport rep")
                (msgs (list (entry "foo" (list (c-rep core:zero)) #f plus))))
  (check-equal! "ir lint: fexport tuple result" '("fexport rep")
                (msgs (list (entry "foo" '()
                                   (c-rep (core:make-tuple (list core:int core:int)))
                                   plus))))
  (check-equal! "ir lint: fexport of no top" '("fexport binder")
                (msgs (list (entry "foo" '() #f
                                   (ir:make-var (e-name "nope") core:lifted #t)))))
  (check-equal! "ir lint: fexport of another module's top" '("fexport binder")
                (msgs (list (entry "foo" '() #f
                                   (ir:make-var (core:make-e "main" "Other" "plus")
                                                core:lifted #t)))))
  (check-equal! "ir lint: fexport of a local" '("fexport binder")
                (msgs (list (entry "foo" '() #f xv))))
  (check-equal! "ir lint: fexport binder not the top's record" '("fexport binder")
                (msgs (list (entry "foo" '() #f
                                   (ir:make-var (e-name "plus") core:lifted #f)))))
  ;; An Addr# string top: the binder is the top's record, but not lifted.
  (check-equal! "ir lint: fexport of an unlifted top" '("fexport binder")
                (let ([n (ir:make-var (e-name "n") core:addr #t)])
                  (map lint-problem-message
                       (lint-ir env (ir:make-module "main" "Decls" 1 '() '()
                                                    (list (ir:make-top
                                                           n (ir:make-string 0)))
                                                    (list #vu8(0)) '()
                                                    (list (entry "foo" '() #f n)))))))
  (check-equal! "ir lint: an fexport problem's text"
                (list (string-append "IR lint: fexport 1: fexport name:"
                                     " (fexport 1 \"1x\" (int bool) int32 #t"
                                     " (var (e \"main\" \"Decls\" \"plus\") lifted #t))"))
                (map lint-problem->string
                     (run (list ok (ir:fexport_entry-with-cname ok "1x"))))))

;;; values

(let ([a (lz "a" 1)]
      [b (lz "b" 2)]
      [vals (ir:make-values (list ir:void (u ev)))]
      [outside '("values outside a fun or let-values tail")])
  (check-equal! "ir lint: values in a fun body" '() (in-fun vals))
  (check-equal! "ir lint: values in a thunk" outside
                (in-fun (let-in a (ir:make-thunk vals) vd)))
  (check-equal! "ir lint: values in an eval rhs" outside
                (in-fun (ir:make-eval yv vals vd)))
  (check-equal! "ir lint: values in a let-values rhs" '()
                (in-fun (ir:make-let-values (list (lvar "s" 3 core:zero #t) b) vals vd)))
  ;; IR-R5: a values void fits only a zero binder (D214).
  (check-equal! "ir lint: values void in a lifted binder" '("values rep")
                (in-fun (ir:make-let-values (list a b) vals vd)))
  (check-equal! "ir lint: values void in an unlifted binder" '("values rep")
                (in-fun (ir:make-let-values (list (lvar "s" 3 core:unlifted #t) b)
                                            vals vd)))
  ;; A pointer sum dummy: void cast to the slot's rep.
  (check-equal! "ir lint: values of a cast void in a lifted binder" '()
                (let ([c (lvar "dummy" 4 core:lifted #t)])
                  (in-fun (ir:make-let-values
                           (list a b)
                           (ir:make-eval c vd (ir:make-values (list (u c) (u ev))))
                           vd))))
  (check-equal! "ir lint: let-values count" '("let-values count")
                (in-fun (ir:make-let-values (list a) vals vd)))
  (check-equal! "ir lint: let-values count in an alt" '("let-values count")
                (in-fun (ir:make-let-values (list a) (case-ev (alt core:default '() vals))
                                            vd))))

;;; case

(let ([n (iv "n" 1)]
      [z (lz "z" 2)]
      [on-ev (lambda alts (in-fun (ir:make-case (u ev) alts)))]
      [lnil (e-name "LNil")])
  (check-equal! "ir lint: zero-width scrutinee"
                '("zero-width scrutinee" "acon scrutinee rep")
                (in-fun (ir:make-case ir:void (list (alt (acon nothing) '() vd)
                                                    (alt (acon just) (list z) vd)))))
  (check-equal! "ir lint: zero-width scrutinee, default only" '()
                (in-fun (ir:make-case ir:void (list (alt core:default '() vd)))))
  (check-equal! "ir lint: zero-width scrutinee, empty case" '()
                (let ([s (lvar "s" 1 core:zero #t)])
                  (in-fun (ir:make-eval s vd (ir:make-case (u s) '())))))
  (check-equal! "ir lint: default not first" '("default not first")
                (on-ev (alt (acon nothing) '() vd) (alt core:default '() vd)))
  (check-equal! "ir lint: default with binders" '("default with binders")
                (on-ev (alt core:default (list z) vd)))
  (check-equal! "ir lint: altcon twice" '("altcon twice")
                (on-ev (alt (acon nothing) '() vd) (alt (acon nothing) '() vd)))
  (check-equal! "ir lint: acon of no constructor" '("acon of no constructor")
                (on-ev (alt (acon (e-name "Nope")) '() vd)))
  (check-equal! "ir lint: acon of a box con" '("acon of a box con")
                (on-ev (alt (acon i-hash) (list n) vd)))
  (check-equal! "ir lint: acon of an erased con" '("acon of an erased con")
                (on-ev (alt (acon (e-name "Age")) (list z) vd)))
  (check-equal! "ir lint: acons of two types" '("acons of two types")
                (on-ev (alt (acon nothing) '() vd) (alt (acon lnil) '() vd)))
  (let ([on-n (lambda alts
                (in-fun (ir:make-eval n (ir:make-atom (lit-int 1))
                                      (ir:make-case (u n) alts))))]
        [lit-alt (lambda (l) (alt (core:make-alit l) '() vd))]
        [num-int (lambda (k) (core:make-num core:int k))])
    (check-equal! "ir lint: alits" '()
                  (on-n (alt core:default '() vd) (lit-alt (num-int 1))
                        (lit-alt (num-int 2))))
    (check-equal! "ir lint: alit twice" '("altcon twice")
                  (on-n (lit-alt (num-int 1)) (lit-alt (num-int 1))))
    (check-equal! "ir lint: alit with binders" '("alit with binders")
                  (on-n (alt (core:make-alit (num-int 1)) (list z) vd)))
    (check-equal! "ir lint: alit rep" '("alit rep")
                  (on-n (lit-alt (core:make-num core:word 1))))
    (check-equal! "ir lint: string alit" '("string alit")
                  (on-n (lit-alt (core:make-string (string->utf8 "a")))))
    (check-equal! "ir lint: label alit" '("label alit")
                  (on-n (lit-alt (core:make-label "x" core:isdata))))))

;;; con

(check-equal! "ir lint: con of no constructor" '("con of no constructor")
              (in-fun (let-in yv (con (e-name "Nope")) vd)))
(check-equal! "ir lint: con of an unboxed worker" '("con of no constructor")
              (in-fun (let-in yv (con (ghc "GHC.Internal.Types" "(##)")) vd)))
(check-equal! "ir lint: con of an erased con" '("con of an erased con")
              (in-fun (let-in yv (con (e-name "Age") (u ev)) vd)))

;;; Strings

(check-equal! "ir lint: string lit" '("string lit")
              (in-fun (ir:make-atom (ir:make-lit (core:make-string (string->utf8 "a"))))))

;;; Labels

(let* ([lbl (ir:make-lit (core:make-label "x" core:isdata))]
       [f (ir:make-var (e-name "f") core:lifted #t)]
       [p (ir:make-var (e-name "p") core:lifted #t)]
       [f-top (ir:make-top f (fun (list (lvar "a" 1 core:addr #t) xv) vd))]
       [g4 '("label lit in a top con or pap")])
  (check-equal! "ir lint: a label lit in a fun" '() (in-fun (ir:make-atom lbl)))
  (check-equal! "ir lint: a label lit in a top pap" g4
                (top-messages (list f-top (ir:make-top p (ir:make-pap f (list lbl))))
                              '()))
  ;; Just's field is lifted: an arg rep problem too.
  (check-equal! "ir lint: a label lit in a top con" (append g4 '("arg rep"))
                (top-messages (list (ir:make-top p (con just lbl))) '())))

;;; Problem text and order

(check-equal! "ir lint: problem text"
              (list (string-append "IR lint: (e \"main\" \"Decls\" \"plus\"): "
                                   "not in scope: (var (l \"y\" 1) lifted #t)"))
              (map lint-problem->string
                   (lint-ir env (module-of (list (ir:make-top plus
                                                              (fun (list xv) (use yv))))
                                           '()))))
(let* ([deep (let loop ([k 30] [e vd])
               (if (= k 0) e (loop (- k 1) (ir:make-let-values '() vd e))))]
       [body (ir:make-case (u xv) (list (alt core:default '() deep)))]
       [text (map lint-problem->string
                  (lint-ir env (module-of (list (ir:make-top plus (fun (list xv) body)))
                                          '())))])
  (check-equal! "ir lint: long text: one problem" 1 (length text))
  (check! "ir lint: long text is cut" (< (string-length (car text)) 300)))
;; Walk order: tops in order, pre-order, left to right.
(check-equal! "ir lint: walk order"
              '("not in scope" "wrong evaluated flag" "tail atom may be a thunk")
              (top-messages (list (ir:make-top plus (fun (list xv) (use yv)))
                                  (ir:make-top (ir:make-var (e-name "t") core:lifted #f)
                                               (fun (list xv) (use xv))))
                            '()))

;;; Shapes from the T07a review's probes

(define lcons (e-name "LCons"))
(define no-unp (e-name "NoUnp"))

;; A strict field of a letrec con: no group con or pap bound at or
;; after it. An earlier one is built by then.
(let ([a (le "a" 1)]
      [b (le "b" 2)]
      [p (le "p" 2)]
      [g (le "g" 3)]
      [held '("strict field holds a group value")])
  (check-equal! "ir lint: a strict field holds a later group con" held
                (in-fun (ir:make-letrec
                         (list (ir:make-bind a (con lcons (lit-int 1) (u b)))
                               (ir:make-bind b (con lcons (lit-int 2) (u a))))
                         vd)))
  (check-equal! "ir lint: a strict field holds a later group pap" held
                (in-fun (ir:make-letrec
                         (list (ir:make-bind g (fun (list (lz "q" 4) (lz "r" 5)) vd))
                               (ir:make-bind a (con lcons (lit-int 1) (u p)))
                               (ir:make-bind p (ir:make-pap g (list (u a)))))
                         vd)))
  (check-equal! "ir lint: a strict field holds itself" held
                (in-fun (ir:make-letrec
                         (list (ir:make-bind a (con lcons (lit-int 1) (u a))))
                         vd)))
  (check-equal! "ir lint: a strict field holds an earlier float" '()
                (in-fun (ir:make-letrec
                         (list (ir:make-bind b (con nothing))
                               (ir:make-bind a (con no-unp (u b) (lit-int 1))))
                         vd)))
  (check-equal! "ir lint: a strict field holds a group fun" '()
                (in-fun (ir:make-letrec
                         (list (ir:make-bind a (con lcons (lit-int 1) (u g)))
                               (ir:make-bind g (fun (list (lz "q" 4)) vd)))
                         vd))))

;; Static cycles of con tops.
(let ([a (ir:make-var (e-name "a") core:lifted #t)]
      [b (ir:make-var (e-name "b") core:lifted #t)]
      [list-cons (ghc "GHC.Internal.Types" ":")])
  (check-equal! "ir lint: static strict cycle"
                '("static cycle through strict fields"
                  "static cycle through strict fields")
                (top-messages (list (ir:make-top a (con lcons (lit-int 1) (u b)))
                                    (ir:make-top b (con lcons (lit-int 2) (u a))))
                              '()))
  (check-equal! "ir lint: static cycle through a lazy field" '()
                (top-messages (list (ir:make-top a (con lcons (lit-int 1) (u b)))
                                    (ir:make-top b (con list-cons (u a) (u b))))
                              '())))

;; Prim result widths.
(let* ([n (iv "n" 1)]
       [m (iv "m" 2)]
       [qr (ir:make-prim (ir:make-primop "quotRemInt#") (list (u n) (u m))
                         ir:can_fail #f)]
       [with-ints (lambda (body)
                    (in-fun (ir:make-eval
                             n (ir:make-atom (lit-int 1))
                             (ir:make-eval m (ir:make-atom (lit-int 2)) body))))]
       [width '("prim result width")])
  (check-equal! "ir lint: a tuple prim in an eval rhs" width
                (with-ints (ir:make-eval (iv "r" 3) qr vd)))
  (check-equal! "ir lint: a tuple prim in a thunk" width
                (with-ints (let-in (lz "t" 3) (ir:make-thunk qr) vd)))
  (check-equal! "ir lint: a tuple prim in a let-values of 1" '("let-values count")
                (with-ints (ir:make-let-values (list (iv "r" 3)) qr vd)))
  (check-equal! "ir lint: a tuple prim in a let-values of 2" '()
                (with-ints (ir:make-let-values (list (iv "r" 3) (iv "s" 4)) qr vd)))
  (let* ([mv (lvar "mv" 3 core:unlifted #t)]
         [rmv (ir:make-prim (ir:make-primop "readMutVar#") (list (u mv) ir:void)
                            ir:read_write_effect #f)]
         [with-mv (lambda (body) (in-fun (ir:make-eval mv (use ev) body)))])
    (check-equal! "ir lint: a utup result in a let-values of 1" '("let-values count")
                  (with-mv (ir:make-let-values (list (lvar "s" 4 core:zero #t)) rmv vd)))
    (check-equal! "ir lint: a utup result in a let-values of 2" '()
                  (with-mv (ir:make-let-values (list (lvar "s" 4 core:zero #t) (lz "a" 5))
                                               rmv vd))))
  ;; catch#: its width is hidden by a reppoly part, but one value, as
  ;; GHC (IR-P7). raise#'s is hidden too, and it never returns.
  (let* ([prim (lambda (occ as eff) (ir:make-prim (ir:make-primop occ) as eff #t))]
         [catch (prim "catch#" (list (u ev) (u ev) ir:void) ir:read_write_effect)]
         [raise-p (prim "raise#" (list (u ev)) ir:throws_exception)]
         [s (lvar "s" 4 core:zero #t)])
    (check-equal! "ir lint: catch# at one value" '()
                  (in-fun (ir:make-let-values (list s (iv "r" 5)) catch vd)))
    (check-equal! "ir lint: catch# at two values" '("more than one value")
                  (in-fun (ir:make-let-values (list s (iv "r" 5) (iv "q" 6)) catch vd)))
    (check-equal! "ir lint: catch# at two values, one zero" '()
                  (in-fun (ir:make-let-values
                           (list s (iv "r" 5) (lvar "z" 6 core:zero #t)) catch vd)))
    (check-equal! "ir lint: raise# at two values" '()
                  (in-fun (ir:make-let-values (list (iv "r" 5) (iv "q" 6)) raise-p vd)))))

;; let-values rhs shapes.
(let ([d (lvar "d" 3 core:double #t)]
      [a (lz "a" 1)]
      [b (lz "b" 2)])
  (check-equal! "ir lint: values rep" '("values rep")
                (in-fun (ir:make-eval
                         d (ir:make-atom (ir:make-lit (core:make-num core:double 1)))
                         (ir:make-let-values (list (iv "a" 1))
                                             (ir:make-values (list (u d)))
                                             vd))))
  (check-equal! "ir lint: an atom fills two binders" '("let-values count")
                (in-fun (ir:make-let-values (list a b) vd vd)))
  (check-equal! "ir lint: an atom fills one binder" '()
                (in-fun (ir:make-let-values (list (lvar "s" 1 core:zero #t)) vd vd)))
  (check-equal! "ir lint: an apply may return a tuple" '()
                (in-fun (ir:make-let-values (list a b) (ir:make-apply ev (list ir:void))
                                            vd))))

;; Acon scrutinee and binder reps.
(let ([n (iv "n" 1)]
      [s (lvar "s" 1 core:unlifted #t)]
      [on-nothing (lambda (x) (ir:make-case (u x) (list (alt (acon nothing) '() vd))))]
      [bad '("acon scrutinee rep")])
  (check-equal! "ir lint: acon on an int scrutinee" bad
                (in-fun (ir:make-eval n (ir:make-atom (lit-int 1)) (on-nothing n))))
  (check-equal! "ir lint: acon on an unlifted scrutinee of a lifted type" bad
                (in-fun (ir:make-eval s (use ev) (on-nothing s))))
  (check-equal! "ir lint: alt binder rep" '("alt binder rep")
                (in-fun (case-ev (alt (acon no-unp)
                                      (list (le "a" 2) (lvar "m" 3 core:word #t))
                                      vd)))))

;; A box con is built with con.
(let ([n (iv "n" 1)])
  (check-equal! "ir lint: con of a box con" '()
                (in-fun (ir:make-eval n (ir:make-atom (lit-int 1))
                                      (let-in (le "y" 2) (con i-hash (u n)) vd)))))

;; Smaller ones.
(let* ([k (core:make-l "k" 2)]
       [jmp (ir:make-jump k (list ir:void))])
  (check-equal! "ir lint: void in an int join param" '("arg rep")
                (in-fun (ir:make-join k (list (iv "z" 3)) vd jmp)))
  (check-equal! "ir lint: jump from a fun in a join body"
                '("jump to a label not in scope")
                (in-fun (ir:make-join k (list (lz "z" 3)) vd
                                      (let-in (le "f" 4) (fun (list (lz "p" 5)) jmp)
                                              vd)))))
(check-equal! "ir lint: same serial, other occ" '("not the binding's record")
              (problems (fun (list xv) (use (le "y" 0)))))
(check-equal! "ir lint: apply of an extid" '("apply of a fn not evaluated")
              (in-fun (ir:make-apply (ir:make-var (ghc "GHC.Internal.Num" "$fNumInt")
                                                  core:lifted #f)
                                     (list ir:void))))
(check-equal! "ir lint: values of a lazy var in a fun body" '()
              (in-fun (ir:make-values (list (u xv)))))

;; The printer: a top with a joinrec, a foreign op with tuple and sum
;; reps, a str atom and a jump reads back.
(let* ([k (core:make-l "k" 2)]
       [op (ir:make-foreign core:ccall core:unsafe (core:make-static "sin" #t)
                            (list core:double (core:make-tuple (list core:zero core:int)))
                            (core:make-sum (list core:word core:lifted)))]
       [t (ir:make-top plus
                       (fun (list xv)
                            (ir:make-joinrec
                             (list (ir:make-jbind k (list (lz "z" 3))
                                                  (ir:make-prim op (list ir:void)
                                                                ir:read_write_effect #t)))
                             (ir:make-jump k (list (ir:make-str 0))))))])
  (check-equal! "ir print: a top reads back"
                '(top (var (e "main" "Decls" "plus") lifted #t)
                      (fun ((var (l "x" 0) lifted #f))
                           (joinrec ((jbind (l "k" 2) ((var (l "z" 3) lifted #f))
                                            (prim (foreign ccall unsafe (static "sin" #t)
                                                           (double (tuple zero int))
                                                           (sum word lifted))
                                                  (void) read_write_effect #t)))
                                    (jump (l "k" 2) ((str 0))))
                           #f))
                (read (open-string-input-port (print-fragment print-ir-top t)))))
