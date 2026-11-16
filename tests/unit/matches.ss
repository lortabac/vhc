;;; Tests for (checker matches): the walk that finds every match, the
;;; match checks through bin/vhc-check (--no-types, the sample's
;;; rename.sls with a clause removed), and that the library types clean.
(import (chezscheme) (tests harness) (tests unit-util) (tests front-end)
        (vhc std)
        (checker matches)
        (prefix (ychr ground-types sx) sx:))

;;; library-matches

(define imports
  "(chezscheme) (vhc std) (vhc match) (prefix (ychr ground-types shapes) sh:)")

;; The library (t) with body. The body starts at line 2, col 1. It
;; must give no diags.
(define (lib-of body)
  (let ([text (string-append "(library (t) (export) (import " imports ")\n" body ")")])
    (let-values ([(lib diags) (ast-of text)])
      (unless (and lib (null? diags))
        (error 'lib-of "diags" (diag-lines diags)))
      lib)))

;; (line col) of each match that library-matches finds in body.
(define (match-locs body)
  (map (lambda (f)
         (let ([l (match-form-loc f)])
           (list (sx:loc-line l) (sx:loc-col l))))
       (library-matches (lib-of body))))

(check-equal! "no match" '() (match-locs "(define (f x) x)"))

;; (line col) of each "(match " in body, which starts at line 2.
(define (text-match-locs body)
  (let line-loop ([lines (split-lines body)] [line 2] [acc '()])
    (cond
      [(null? lines) (reverse acc)]
      [else
       (let ([s (car lines)])
         (line-loop (cdr lines)
                    (+ line 1)
                    (let col-loop ([i 0] [acc acc])
                      (cond
                        [(> (+ i 7) (string-length s)) acc]
                        [(string=? (substring s i (+ i 7)) "(match ")
                         (col-loop (+ i 1) (cons (list line (+ i 1)) acc))]
                        [else (col-loop (+ i 1) acc)]))))])))

;; A match in each form and in each field that can hold an expr.
(define every-form
  (string-append
   "(define (f x)\n"
   "  (list (match x [(sh:red) 1] [else 0])\n"
   "   (let ([a (match x [(sh:red) 1] [else 0])]) a)\n"
   "   (let* () (match x [(sh:red) 1] [else 0]))\n"
   "   (letrec () (match x [(sh:red) (match x [(sh:red) 1] [else 0])]\n"
   "                       [else 0]))\n"
   "   (let loop () (match x [(sh:red) 1] [else 0]))\n"
   "   (begin (match x [(sh:red) 1] [else 0]))\n"
   "   (let-values ([(a) (match x [(sh:red) 1] [else 0])]) a)\n"
   "   (if #t (match x [(sh:red) 1] [else 0]) 0)\n"
   "   (cond [#t (match x [(sh:red) 1] [else 0])] [else 0])\n"
   "   (case 1 [(1) 2] [else (match x [(sh:red) 1] [else 0])])\n"
   "   (when #t (match x [(sh:red) 1] [else 0]))\n"
   "   (and (match x [(sh:red) #t] [else #f]))\n"
   "   (lambda () (match x [(sh:red) 1] [else 0]))\n"
   "   (match x [(sh:red) 1] [else 0])\n"
   "   (match x [(sh:red) 1] [else (match x [(sh:red) 1] [else 0])])\n"
   "   (guard (c [#t 0]) (match x [(sh:red) 1] [else 0]))\n"
   "   (let ([g (case-lambda [() (match x [(sh:red) 1] [else 0])])]) g)\n"
   "   (lambda () (define y (match x [(sh:red) 1] [else 0])) y)\n"
   "   `(a ,(match x [(sh:red) 'b] [else 'c]))\n"
   "   (match (match x [(sh:red) 1] [else 0]) [(sh:red) 1] [else 0])\n"
   "   (set! x (match x [(sh:red) 1] [else 0]))\n"
   "   (unless #t (match x [(sh:red) 1] [else 0]))\n"
   "   (assert (match x [(sh:red) #t] [else #f]))\n"
   "   (parameterize () (match x [(sh:red) 1] [else 0]))\n"
   "   (if (match x [(sh:red) #t] [else #f]) 1 0)\n"
   "   (cond [(match x [(sh:red) #t] [else #f]) 1] [else 0])\n"
   "   (cond [(assq 1 '()) => (match x [(sh:red) cdr] [else cdr])] [else 0])\n"
   "   (cond [#t 1] [else (match x [(sh:red) 1] [else 0])])\n"
   "   (case (match x [(sh:red) 1] [else 0]) [(1) 2] [else 0])\n"
   "   (guard (c [(match x [(sh:red) #t] [else #f]) 0]) 1)\n"
   "   (guard (c [(assq 1 '()) => (match x [(sh:red) cdr] [else cdr])]) 1)\n"
   "   (guard (c [#t 0] [else (match x [(sh:red) 1] [else 0])]) 1)\n"
   "   `(a ,@(match x [(sh:red) '()] [else '()]))\n"
   "   (let loop ([i (match x [(sh:red) 1] [else 0])]) i)\n"
   "   ((match x [(sh:red) car] [else car]) '(1))\n"
   "   (let ([p (make-parameter 1)])\n"
   "     (parameterize ([p (match x [(sh:red) 1] [else 0])]) 1))\n"
   "   (or (match x [(sh:red) #f] [else #f]))))\n"
   "(define y (match 1 [(sh:red) 1] [else 0]))\n"
   "(match 1 [(sh:red) 1] [else 0])"))

(check-equal! "every form: 42 matches" 42 (length (text-match-locs every-form)))
(check-equal! "every form: all found, in source order"
              (text-match-locs every-form) (match-locs every-form))

;; The clauses and the else of a match are kept.
(let ([fs (library-matches (lib-of "(match 1 [(sh:red) 1] [(sh:blue) 2])"))])
  (check-equal! "one match" 1 (length fs))
  (check-equal! "its clauses" 2 (length (match-form-clauses (car fs))))
  (check! "no else" (sx:no_else? (sx:at-node (match-form-else (car fs))))))

;;; Through bin/vhc-check

(define (vhc-check args)
  (run-capture (string-append (scheme-bin) " --script bin/vhc-check " args)))

;; No match checks without types.
(let-values ([(status out err)
              (vhc-check "--no-types tests/checker/fail/match-missing.sls")])
  (check-equal! "--no-types, missing case: status 0" 0 status)
  (check-equal! "--no-types, missing case: no output" "" (string-append out err)))

(let-values ([(status out err)
              (vhc-check "--no-types tests/checker/fail/match-redundant.sls")])
  (check-equal! "--no-types, redundant: status 0" 0 status)
  (check-equal! "--no-types, redundant: no output" "" (string-append out err)))

;; The sample's rename.sls without its generic app clause, as a copy
;; under build/. Its imports are the real sample libraries.
(define rename-dir "build/test-cli/matches/tests/sample")
(define rename-copy (string-append rename-dir "/rename.sls"))
(define app-clause "      [(core:app fn args) (rename-call! s scope form fn args)]")

(system (string-append "rm -rf " rename-dir " && mkdir -p " rename-dir))

(let* ([lines (split-lines (slurp "tests/sample/rename.sls"))]
       [kept (filter (lambda (l) (not (string=? l app-clause))) lines)])
  (check-equal! "rename.sls: one line removed" (- (length lines) 1) (length kept))
  (check-equal! "rename.sls: the line is 206" app-clause (list-ref lines 205))
  (call-with-output-file rename-copy
    (lambda (p) (for-each (lambda (l) (display l p) (newline p)) kept))))

(let-values ([(status out err) (vhc-check rename-copy)])
  (check-equal! "rename.sls copy: status 1" 1 status)
  (check-equal! "rename.sls copy: the missing case"
                (string-append
                 rename-copy
                 ":196:5: error: missing case: (core:app (core:ref _ _) _)\n")
                err)
  (check-equal! "rename.sls copy: no stdout" "" out))

;; The sample as it is has no match diag.
(let-values ([(status out err) (vhc-check "tests/sample")])
  (check-equal! "tests/sample typed: status 0" 0 status)
  (check-equal! "tests/sample typed: no output" "" (string-append out err)))

;; A match with only an else: no diag, and the subject is free.
(define else-dir "build/test-cli/matches/else/tests/checker")
(define else-file (string-append else-dir "/else-only.sls"))

(system (string-append "rm -rf " else-dir " && mkdir -p " else-dir))
(call-with-output-file else-file
  (lambda (p)
    (display "(library (tests checker else-only)
  (export else-only)
  (import (chezscheme) (vhc match))
  (define (else-only x) (match x [else 1])))
" p)))

(let-values ([(status out err) (vhc-check else-file)])
  (check-equal! "else only: status 0" 0 status)
  (check-equal! "else only: no output" "" (string-append out err)))

(let-values ([(status out err) (vhc-check (string-append "--dump-interface " else-file))])
  (check-equal! "else only: status 0 with --dump-interface" 0 status)
  (check! "else only: α → number" (contains? out "else-only : α → number")))

;;; The library types clean

;; It is typed, and no diag is in it. The libraries it imports still
;; have type errors of their own.
(let-values ([(status out err) (vhc-check "--dump-interface checker/matches.sls")])
  (check! "matches.sls is typed"
          (contains? out "match-diags : scope sx:library list(check_diag:diag)"))
  (check! "matches.sls: no diag in it" (not (contains? err "checker/matches.sls:")))
  (check! "matches.sls: no internal error" (not (contains? err "vhc-check: "))))
