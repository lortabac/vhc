;;; (vhc backend codegen) and the .so of vhc-backend compile (spec §9.1,
;;; S04.T01): forms of hand-built IR compared as datums, then
;;; tests/codegen/funs.vcore compiled at levels 3 and 2, loaded in this
;;; process and called, then the same through bin/vhc-backend.
(import (chezscheme) (tests harness) (tests unit-util)
        (vhc core read)
        (only (vhc core text) diag->line)
        (vhc backend lower)
        (vhc backend ir-lint)
        (vhc backend codegen)
        (only (vhc runtime apply) apply1)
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

;; The define of f in those forms, and its lambda, and the lambda's
;; body.
(define (fun-code params body) (cadr (fun-forms params body)))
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

;;; Not yet

(define (not-yet-of tops) (error-text (lambda () (module->forms (module-of tops '())))))

;; The text of the error of a module with one top f = fun [x] body.
(define (not-yet-body body) (not-yet-of (list (top "f" (fun (list x) body)))))

(check-equal! "not yet: thunk top" "not yet: thunk top (S04.T02)"
              (not-yet-of (list (top "t" (ir:make-thunk (atom (int 1)))))))
(check-equal! "not yet: con top" "not yet: con top (S04.T03)"
              (not-yet-of (list (top "c" (ir:make-con (top-name "C") '())))))
(let ([lazy (local-var "l" 5 core:lifted #f)]
      [value (local-var "v" 6 core:lifted #t)])
  (check-equal! "not yet: eval that forces" "not yet: eval that forces (S04.T02)"
                (not-yet-of
                 (list (top "f" (fun (list lazy)
                                     (ir:make-eval value (atom (use lazy))
                                                   (atom (use value)))))))))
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

;; Codegen can't do Tail's forces yet: an internal error, no .so.
(let ([out (string-append work "/cli-bad")]
      [path "tests/lower/tail.vcore"])
  (let-values ([(status o e) (vhc-backend (string-append "compile --out " out " " path))])
    (check-equal! "cli, not yet: status 2" 2 status)
    (check-equal! "cli, not yet: message"
                  (string-append "vhc-backend: " path ": internal error: Exception in"
                                 " eval->datum: not yet: eval that forces (S04.T02)\n")
                  e)
    (check! "cli, not yet: no .so"
            (not (file-exists? (string-append out "/main/Tail.so"))))))
