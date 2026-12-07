;;; (vhc backend statics): the occs and keys of static forms, the
;;; entries, and float-statics on tests/lower/static-forms.vcore (the
;;; rewritten sites, the new tops, the extids, the internal errors),
;;; then a diag in a new top through bin/vhc-backend
;;; (tests/lower/static-diag.vcore): it points at the entry the top
;;; came from.
(import (chezscheme) (tests harness) (tests unit-util) (tests iface-stubs)
        (only (ychr var) compound? term-functor term-args)
        (vhc core read)
        (vhc core lint)
        (only (vhc core text) diag->line)
        (vhc backend statics)
        (only (vhc backend iface) fnv1a-128)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types core_file) cf:)
        (prefix (ychr ground-types iface) iface:))

;;; Helpers

;; sym without its xxx__ prefix (core__).
(define (strip-prefix sym)
  (let* ([s (symbol->string sym)]
         [n (string-length s)])
    (let loop ([i 0])
      (cond
        [(>= (+ i 1) n) sym]
        [(and (char=? (string-ref s i) #\_) (char=? (string-ref s (+ i 1)) #\_))
         (string->symbol (substring s (+ i 2) n))]
        [else (loop (+ i 1))]))))

;; A term as a datum, prefixes dropped.
(define (->datum v)
  (cond
    [(compound? v)
     (cons (strip-prefix (term-functor v)) (map ->datum (vector->list (term-args v))))]
    [(pair? v) (map ->datum v)]
    [(symbol? v) (strip-prefix v)]
    [else v]))

;; The message and irritants of what (thunk) raises, or "no error".
(define (raised thunk)
  (guard (c [(message-condition? c)
             (cons (condition-message c)
                   (if (irritants-condition? c) (condition-irritants c) '()))])
    (thunk)
    "no error"))

(define (floated v)
  (let-values ([(fv origins) (float-statics v)])
    fv))

(define (origins-of v)
  (let-values ([(fv origins) (float-statics v)])
    origins))

;;; Occs

(check-equal! "static-occ" "$static:12" (static-occ 12))
(check-equal! "static-occ-index of static-occ" '(0 7 123)
              (map (lambda (k) (static-occ-index (static-occ k))) '(0 7 123)))
(check-equal! "static-occ-index: not a static occ" '(#f #f #f #f #f #f)
              (map static-occ-index
                   '("$static:" "$static:01" "$static:-1" "$static:x" "static:0" "f")))

;;; Keys

;; The key of unit:mname:k as one 128-bit number.
(define (whole unit mname k)
  (let-values ([(k1 k2) (static-key unit mname k)])
    (+ (* k1 (expt 2 64)) k2)))

;; Values from a separate Python FNV-1a 128.
(check-equal! "static-key main:M:0"
              '(6540470515803724560 10965796443800324795)
              (call-with-values (lambda () (static-key "main" "M" 0)) list))
(check-equal! "static-key main:StaticForms:0"
              '(5769771216989831222 8554645658115389937)
              (call-with-values (lambda () (static-key "main" "StaticForms" 0)) list))
(check-equal! "static-key: k1 high, k2 low of fnv1a-128 of UNIT:MODULE:K"
              (fnv1a-128 (string->utf8 "ghc-internal:GHC.Internal.Base:41"))
              (whole "ghc-internal" "GHC.Internal.Base" 41))

;; The range test: every half in [0, 2^64), over many keys, and no
;; two keys the same.
(let* ([ks (iota 300)]
       [triples (append (map (lambda (k) (list "main" "M" k)) ks)
                        (map (lambda (k) (list "ghc-internal" "GHC.Internal.Base" k)) ks)
                        (map (lambda (k) (list "x" "Y.Z" k)) ks))]
       [halves (map (lambda (t)
                      (call-with-values
                          (lambda () (static-key (car t) (cadr t) (caddr t)))
                        list))
                    triples)])
  (check! "static-key: halves in [0, 2^64)"
          (for-all (lambda (h)
                     (for-all (lambda (x) (and (exact? x) (<= 0 x) (< x (expt 2 64)))) h))
                   halves))
  (check-equal! "static-key: no two keys the same"
                (length halves)
                (let ([seen (make-hashtable equal-hash equal?)])
                  (for-each (lambda (h) (hashtable-set! seen h #t)) halves)
                  (hashtable-size seen))))

;;; Entries

(define (key-list unit mname k)
  (call-with-values (lambda () (static-key unit mname k)) list))

(let ([es (static-entries "main" "M" '("f" "$static:1" "x" "$static:0" "$static:01"))])
  (check-equal! "static-entries: K order, other occs skipped"
                '("$static:0" "$static:1")
                (map iface:static-top es))
  (check-equal! "static-entries: the keys"
                (map (lambda (k) (key-list "main" "M" k)) '(0 1))
                (map (lambda (s) (list (iface:static-k1 s) (iface:static-k2 s))) es)))
(check-equal! "static-entries: none" '() (static-entries "main" "M" '("f" "g")))

;;; float-statics on static-forms.vcore

(define path "tests/lower/static-forms.vcore")

(define (read-fixture path)
  (let-values ([(v diags) (read-core-file path)])
    (check-equal! (string-append path ": reads") '() (map diag->line diags))
    (unless v (error 'read-fixture "does not read" path))
    v))

(define v (read-fixture path))

;; The occ of the top bind d, a datum: (nonrec (id (e U M OCC) …) rhs),
;; or the first def's of (rec ((def (id (e U M OCC) …) rhs) …)).
(define (bind-occ d)
  (let ([bndr (if (eq? (car d) 'rec) (cadr (car (cadr d))) (cadr d))])
    (list-ref (cadr bndr) 3)))

(define fv (floated v))
(define binds (map ->datum (cf:vcore-binds fv)))

(define (bind-of occ)
  (or (find (lambda (b) (string=? (bind-occ b) occ)) binds)
      (error 'bind-of "no bind" occ)))
(define (rhs-of occ) (caddr (bind-of occ)))
(define (type-of occ) (caddr (cadr (bind-of occ))))

(define (me occ) (list 'e "main" "StaticForms" occ))
(define (ghc m occ) (list 'e "ghc-internal" m occ))
(define int-ty `(tcon ,(ghc "GHC.Internal.Types" "Int") ()))
(define (sp-ty a) `(tcon ,(ghc "GHC.Internal.StaticPtr" "StaticPtr") (,a)))
(define (boxed n) `(app (var ,(ghc "GHC.Internal.Types" "I#")) ((lit (num int ,n)))))
(define (unpack str)
  `(app (var ,(ghc "GHC.Internal.CString" "unpackCString#"))
        ((lit (string ,(string->utf8 str))))))
(define (src-loc line col)
  `(app (var ,(ghc "GHC.Internal.Tuple" "(,)"))
        ((tyarg ,int-ty) (tyarg ,int-ty) ,(boxed line) ,(boxed col))))
;; The StaticPtr value of form k, at type ty, with loc (line, col)
;; and e.
(define (static-value k ty line col e)
  (let-values ([(k1 k2) (static-key "main" "StaticForms" k)])
    `(app (var ,(ghc "GHC.Internal.StaticPtr" "StaticPtr"))
          ((tyarg ,ty) (lit (num word64 ,k1)) (lit (num word64 ,k2))
           (app (var ,(ghc "GHC.Internal.StaticPtr" "StaticPtrInfo"))
                (,(unpack "main") ,(unpack "StaticForms") ,(src-loc line col)))
           ,e))))
(define (new-top k ty rhs)
  `(nonrec (id ,(me (static-occ k)) ,ty lifted #f) ,rhs))

(check-equal! "float: the entries, then 8 new tops in K order"
              (append '("val" "p1" "f" "p2" "poly" "nested" "both")
                      (map static-occ (iota 8)))
              (map bind-occ binds))
(check-equal! "float: origins (nested's inner form comes from nested)"
              '#(0 1 2 3 4 5 6 1 2 3 4 5 6 6 5)
              (origins-of v))

(check-equal! "float: p1's site is $static:0" `(var ,(me "$static:0")) (rhs-of "p1"))
(check-equal! "float: $static:0, e an own CAF"
              (new-top 0 (sp-ty int-ty) (static-value 0 int-ty 1 2 `(var ,(me "val"))))
              (bind-of "$static:0"))
(check-equal! "float: f's site under the lambda"
              `(lam ((id (l "x" 0) ,int-ty lifted #f)) (var ,(me "$static:1")))
              (rhs-of "f"))
(let ([ii `(arrow tt many ,int-ty ,int-ty)])
  (check-equal! "float: $static:1, e a function"
                (new-top 1 (sp-ty ii)
                         (static-value 1 ii 3 4 `(lam ((id (l "y" 1) ,int-ty lifted #f))
                                                      (var (l "y" 1)))))
                (bind-of "$static:1")))
(check-equal! "float: $static:2, e CAF-shaped"
              (new-top 2 (sp-ty int-ty)
                       (static-value 2 int-ty 5 6
                                     `(app (var ,(ghc "GHC.Internal.Types" "I#"))
                                           ((app (var ,(ghc "GHC.Internal.Prim" "+#"))
                                                 ((lit (num int 1)) (lit (num int 2))))))))
              (bind-of "$static:2"))

;; poly: the site applies $static:3 to the type binder a (serial 1);
;; the new top abstracts it, in its TYPE and its rhs.
(let* ([a-bndr (car (cadr (rhs-of "poly")))]
       [a `(tv (l "a" 1))]
       [la `(tcon ,(ghc "GHC.Internal.Types" "List") (,a))]
       [ty `(arrow tt many ,la ,la)])
  (check-equal! "float: poly's site applies $static:3 to a"
                `(app (var ,(me "$static:3")) ((tyarg ,a)))
                (caddr (rhs-of "poly")))
  (check-equal! "float: $static:3 abstracts a"
                (new-top 3 `(forall ,a-bndr specified ,(sp-ty ty))
                         `(lam (,a-bndr)
                               ,(static-value 3 ty 7 8
                                              `(lam ((id (l "ys" 3) ,la lifted #f))
                                                    (var (l "ys" 3))))))
                (bind-of "$static:3")))

(check-equal! "float: nested's outer form is $static:4, its e the inner $static:7"
              (list `(var ,(me "$static:4")) `(var ,(me "$static:7")))
              (list (rhs-of "nested")
                    (list-ref (caddr (caddr (bind-of "$static:4"))) 4)))
(check-equal! "float: $static:7 is the inner form"
              (new-top 7 (sp-ty int-ty) (static-value 7 int-ty 11 12 `(var ,(me "val"))))
              (bind-of "$static:7"))
(check-equal! "float: both, left to right"
              `(app (var ,(ghc "GHC.Internal.Tuple" "(,)"))
                    ((tyarg ,(sp-ty int-ty)) (tyarg ,(sp-ty int-ty))
                     (var ,(me "$static:5")) (var ,(me "$static:6"))))
              (rhs-of "both"))

;; The extids: unpackCString# and the two workers are added, in name
;; order; makeStatic stays.
(define (extid-names x)
  (map (lambda (e) (->datum (core:extid-name e))) (cf:vcore-extids x)))
(check-equal! "float: the extids"
              (list (ghc "GHC.Internal.CString" "unpackCString#")
                    (ghc "GHC.Internal.Prim" "+#")
                    (ghc "GHC.Internal.StaticPtr" "StaticPtr")
                    (ghc "GHC.Internal.StaticPtr" "StaticPtrInfo")
                    (ghc "GHC.Internal.StaticPtr.Internal" "makeStatic")
                    (ghc "GHC.Internal.Tuple" "(,)")
                    (ghc "GHC.Internal.Types" "I#"))
              (extid-names fv))
(check-equal! "float: the worker extids"
              (list `(extid ,(ghc "GHC.Internal.StaticPtr" "StaticPtrInfo")
                            (arrow tt one
                                   (tcon ,(ghc "GHC.Internal.Types" "List")
                                         ((tcon ,(ghc "GHC.Internal.Types" "Char") ())))
                                   (arrow tt one
                                          (tcon ,(ghc "GHC.Internal.Types" "List")
                                                ((tcon ,(ghc "GHC.Internal.Types" "Char")
                                                       ())))
                                          (arrow tt one
                                                 (tcon ,(ghc "GHC.Internal.Tuple" "Tuple2")
                                                       (,int-ty ,int-ty))
                                                 (tcon ,(ghc "GHC.Internal.StaticPtr"
                                                             "StaticPtrInfo")
                                                       ()))))
                            lifted worker))
              (filter (lambda (d)
                        (equal? (cadr d) (ghc "GHC.Internal.StaticPtr" "StaticPtrInfo")))
                      (map ->datum (cf:vcore-extids fv))))

;; The floated module still lints clean (Core Lint 1: scopes, arities).
(check-equal! "float: lints clean" '() (map diag->line (lint-vcore path fv)))

;; Floating again changes nothing: no site is left, the extids are
;; there.
(let ([again (floated fv)])
  (check-equal! "float again: same binds" binds (map ->datum (cf:vcore-binds again)))
  (check-equal! "float again: same extids" (extid-names fv) (extid-names again)))

;; A module with no makeStatic extid comes back as it is.
(let* ([one (cf:vcore-with-binds v (list (car (cf:vcore-binds v))))]
       [plain (cf:vcore-with-extids one
                                    (filter (lambda (x)
                                              (not (makestatic-id? (core:extid-name x))))
                                            (cf:vcore-extids v)))])
  (let-values ([(fv origins) (float-statics plain)])
    (check! "no makeStatic extid: the same module" (eq? plain fv))
    (check-equal! "no makeStatic extid: origins" '#(0) origins)))

;;; Internal errors, and lets in scope

;; The module with the one top bad = rhs. Its type does not matter to
;; the float.
(define int-type
  (core:make-tcon (core:make-e "ghc-internal" "GHC.Internal.Types" "Int") '()))
(define (with-top rhs)
  (let ([bad (core:make-id (core:make-e "main" "StaticForms" "bad") int-type
                           core:lifted #f)])
    (cf:vcore-with-binds v (list (core:make-nonrec bad rhs)))))
(define make-static-var
  (core:make-var
   (core:make-e "ghc-internal" "GHC.Internal.StaticPtr.Internal" "makeStatic")))
(define zero (core:make-lit (core:make-num core:int 0)))
(define (local occ n) (core:make-l occ n))
(define (bndr occ n) (core:make-id (local occ n) int-type core:lifted #f))
(define (ref occ n) (core:make-var (local occ n)))
;; makeStatic @Int loc e
(define (static-at loc e)
  (core:make-app make-static-var (list (core:make-tyarg int-type) loc e)))
(define (static-app e) (static-at zero e))
;; \x -> body
(define (lam-x body) (core:make-lam (list (bndr "x" 0)) body))
;; let occ_n = rhs in body
(define (let-of occ n rhs body) (core:make-let (core:make-nonrec (bndr occ n) rhs) body))
(define (raised-by rhs) (raised (lambda () (floated (with-top rhs)))))
(define free-x '("static form with a free local variable" "x"))
(define not-saturated '("makeStatic that is not saturated"))

(check-equal! "a free lambda variable is an internal error that names it" free-x
              (raised-by (lam-x (static-app (ref "x" 0)))))
(check-equal! "a free variable in loc too" free-x
              (raised-by (lam-x (static-at (ref "x" 0) zero))))
(check-equal! "a variable bound inside e is fine" "no error"
              (raised-by (static-app (lam-x (ref "x" 0)))))
(check-equal! "a let of a lambda variable is an internal error that names the form's"
              '("static form with a free local variable" "z")
              (raised-by (lam-x (let-of "z" 1 (ref "x" 0) (static-app (ref "z" 1))))))
(check-equal! "a closed let under a lambda is fine" "no error"
              (raised-by (lam-x (let-of "z" 1 zero (static-app (ref "z" 1))))))
(check-equal! "a lambda variable two lets deep names the form's"
              '("static form with a free local variable" "z")
              (raised-by (lam-x (let-of "y" 1 (ref "x" 0)
                                        (let-of "z" 2 (ref "y" 1)
                                                (static-app (ref "z" 2)))))))
;; case scrut of occ_n alts
(define (case-of scrut occ n alts) (core:make-case scrut (bndr occ n) int-type alts))
(define (default-alt rhs) (core:make-alt core:default '() rhs))
(check-equal! "a closed strict let is fine" "no error"
              (raised-by (lam-x (case-of zero "y" 1
                                         (list (default-alt (static-app (ref "y" 1))))))))
(check-equal! "a strict let of a lambda variable names its binder"
              '("static form with a free local variable" "y")
              (raised-by (lam-x (case-of (ref "x" 0) "y" 1
                                         (list (default-alt (static-app (ref "y" 1))))))))
(define one-alt (core:make-alit (core:make-num core:int 1)))
(define i-hash-alt
  (core:make-acon (core:make-e "ghc-internal" "GHC.Internal.Types" "I#")))
(check-equal! "the binder of a case with two alts is an internal error"
              '("static form with a free local variable" "b")
              (raised-by (case-of zero "b" 1
                                  (list (default-alt (static-app (ref "b" 1)))
                                        (core:make-alt one-alt '() zero)))))
(check-equal! "an alt binder is an internal error"
              '("static form with a free local variable" "n")
              (raised-by (case-of zero "b" 1
                                  (list (core:make-alt i-hash-alt (list (bndr "n" 2))
                                                       (static-app (ref "n" 2)))))))
(check-equal! "an under-applied makeStatic is an internal error" not-saturated
              (raised-by (core:make-app make-static-var
                                        (list (core:make-tyarg int-type) zero))))
(check-equal! "an over-applied makeStatic is an internal error" not-saturated
              (raised-by (core:make-app (static-app zero) (list zero))))
(check-equal! "a bare makeStatic is an internal error" not-saturated
              (raised-by make-static-var))
(check-equal! "no StaticPtr extdecl is an internal error"
              '("no extdecl: the plugin's externals should name it"
                "ghc-internal:GHC.Internal.StaticPtr.StaticPtr")
              (raised (lambda ()
                        (floated
                         (cf:vcore-with-extdecls
                          v
                          (filter (lambda (x)
                                    (not (equal? (cadr (->datum (core:extdecl-decl x)))
                                                 (ghc "GHC.Internal.StaticPtr" "StaticPtr"))))
                                  (cf:vcore-extdecls v)))))))

;;; float-statics on static-scope.vcore: closed local lets taken
;;; along (Note [Closed local lets]), and the type binders in scope.

(define scope-path "tests/lower/static-scope.vcore")
(define sv (read-fixture scope-path))
(define sfv (floated sv))
(define sbinds (map ->datum (cf:vcore-binds sfv)))

(define (sbind-of occ)
  (or (find (lambda (b) (string=? (bind-occ b) occ)) sbinds)
      (error 'sbind-of "no bind" occ)))
(define (srhs-of occ) (caddr (sbind-of occ)))
(define (sme occ) (list 'e "main" "StaticScope" occ))

;; The lets at the head of e, as (bind …), and what is under them.
(define (let-binds e)
  (if (eq? (car e) 'let) (cons (cadr e) (let-binds (caddr e))) '()))
(define (under-lets e)
  (if (eq? (car e) 'let) (under-lets (caddr e)) e))
;; The StaticPtr app's last arg: e.
(define (static-e value) (list-ref (caddr value) 4))

(check-equal! "scope: lints clean" '() (map diag->line (lint-vcore scope-path sfv)))
(check-equal! "scope: origins" '#(0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 6 7 8 9 9)
              (origins-of sv))

;; localGo: the rec group go goes into $static:0, as it is.
(let ([go-let (caddr (srhs-of "localGo"))])
  (check-equal! "scope: localGo keeps its let, the site is $static:0"
                `(var ,(sme "$static:0"))
                (caddr go-let))
  (check-equal! "scope: $static:0 takes go along" (list (cadr go-let))
                (let-binds (srhs-of "$static:0")))
  (check-equal! "scope: $static:0's e is go" '(var (l "go" 1))
                (static-e (under-lets (srhs-of "$static:0")))))

;; localXs: the rec CAF xs.
(check-equal! "scope: $static:1 takes xs along"
              (list (cadr (srhs-of "localXs")))
              (let-binds (srhs-of "$static:1")))

;; chain: d needs c, u is not taken; the order stays.
(check-equal! "scope: $static:2 takes c then d, not u" '("c" "d")
              (map (lambda (b) (cadr (cadr (cadr b))))
                   (let-binds (srhs-of "$static:2"))))

;; selfGo: the site is in go's own group. The copy is the group as
;; walked: it refers to $static:3 itself.
(let ([copy (car (let-binds (srhs-of "$static:3")))])
  (check-equal! "scope: $static:3 takes the walked group"
                (cadr (srhs-of "selfGo"))
                copy)
  (check! "scope: the group refers to $static:3"
          (contains? (format "~s" copy) "$static:3")))

;; two: c from the lam, a from the alt: the site's type args and the
;; top's binders, outer first.
(let* ([c '(tv (l "c" 1))]
       [a '(tv (l "a" 4))]
       [top (sbind-of "$static:4")]
       [type (caddr (cadr top))])
  (check! "scope: two's site is $static:4 @c @a"
          (contains? (format "~s" (srhs-of "two"))
                     (format "~s"
                             `(app (var ,(sme "$static:4")) ((tyarg ,c) (tyarg ,a))))))
  (check-equal! "scope: $static:4 is forall c a"
                '((l "c" 1) (l "a" 4))
                (list (cadr (cadr type)) (cadr (cadr (cadddr type)))))
  (check-equal! "scope: $static:4 abstracts c then a"
                '((l "c" 1) (l "a" 4))
                (map cadr (cadr (caddr top)))))

;; rf: a site in a top-level rec group.
(check! "scope: rf's site is $static:5"
        (contains? (format "~s" (sbind-of "rf")) (format "~s" `(var ,(sme "$static:5")))))

;; Strict lets (case rhs of x { DEFAULT -> … }) are copied as the case,
;; of the StaticPtr's type, around the value.
(define sp-int `(tcon ,(ghc "GHC.Internal.StaticPtr" "StaticPtr") (,int-ty)))
;; (case scrut bndr type ((alt default () rhs))) without its rhs.
(define (case-shape e)
  (list (car e) (cadr e) (caddr e) (cadddr e)
        (map (lambda (a) (list (car a) (cadr a) (caddr a))) (list-ref e 4))))

(check-equal! "scope: $static:6 is case I# 35 of x { DEFAULT -> … }"
              `(case ,(boxed 35) (id (l "x" 1) ,int-ty lifted #f) ,sp-int
                     ((alt default ())))
              (case-shape (srhs-of "$static:6")))
(check-equal! "scope: bangX's two forms both take x"
              '((l "x" 1) (l "x" 1))
              (map (lambda (k) (cadr (caddr (srhs-of (static-occ k))))) '(6 7)))
(let ([rhs (srhs-of "$static:8")])
  (check-equal! "scope: $static:8 takes the lazy c, then the strict x" '(let case)
                (list (car rhs) (car (caddr rhs))))
  (check-equal! "scope: the case scrutinizes c" '(var (l "c" 0))
                (cadr (caddr rhs))))
(check-equal! "scope: $static:9 takes an unlifted strict y"
              `(case (app (var ,(ghc "GHC.Internal.Prim" "+#"))
                          ((lit (num int 1)) (lit (num int 2))))
                 (id (l "y" 0) (tcon ,(ghc "GHC.Internal.Prim" "Int#") ()) int #f)
                 ,sp-int
                 ((alt default ())))
              (case-shape (srhs-of "$static:9")))

;; bangNest: the strict let's rhs is a static form ($static:10). The
;; copy in $static:11 is the walked case, so it holds $static:10, not
;; a second form.
(check-equal! "scope: $static:11's case scrutinizes $static:10"
              `(var ,(sme "$static:10"))
              (cadr (srhs-of "$static:11")))
(check-equal! "scope: bangNest makes two forms, no more" "$static:11"
              (bind-occ (list-ref sbinds (- (length sbinds) 1))))

;;; A diag in a new top, through bin/vhc-backend

(define work "build/test-statics")
(system (string-append "rm -rf " work " && mkdir -p " work))

(define diag-path "tests/lower/static-diag.vcore")

;; unpackCString# is an extid of static-diag.vcore already: not added
;; twice.
(let ([dv (read-vcore diag-path)])
  (check-equal! "static-diag: unpackCString# once" 1
                (length (filter (lambda (x)
                                  (equal? (->datum (core:extid-name x))
                                          (ghc "GHC.Internal.CString" "unpackCString#")))
                                (cf:vcore-extids dv)))))

(let* ([stubs (write-stub-ifaces! (string-append work "/stubs")
                                  (list (read-vcore diag-path)))]
       [out (string-append work "/out")]
       [dv (let-values ([(v diags) (read-core-file diag-path)]) v)]
       ;; lab is entry 1; its new top is entry 3 of the floated module.
       [line (+ (binds-first-line dv) 1)])
  (let-values ([(status o e)
                (run-capture (string-append "timeout 120 " (scheme-bin)
                                            " --script bin/vhc-backend compile"
                                            " --iface-dir "
                                            stubs " --out " out " " diag-path))])
    (check-equal! "static-diag: exit 1" 1 status)
    (check! "static-diag: the diag is at lab's line"
            (contains? (string-append o e)
                       (string-append diag-path ":" (number->string line) ":1:")))
    (check! "static-diag: unsupported in M2"
            (contains? (string-append o e) "unsupported in M2"))))
