;;; Tests for (vhc core read): the format line, the header, names,
;;; reps, types, coercions, binders and INFO, literals, expressions,
;;; extid, binding, rule and spec entries, the serial check, the shape
;;; checks and the file loop (spec §6.1, D163).
(import (chezscheme) (tests harness) (vhc std)
        (vhc core read)
        (only (vhc core text) diag->line)
        (only (ychr var) compound? term-functor term-args)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types core_file) cf:))

;;; Helpers

;; The value of a term as a datum: (tv (l "a" 0)), with the core__
;; prefix dropped. Lists stay lists.
(define (term->datum v)
  (cond
    [(compound? v)
     (cons (strip (term-functor v)) (map term->datum (vector->list (term-args v))))]
    [(pair? v) (map term->datum v)]
    [(symbol? v) (strip v)]
    [else v]))

(define (strip sym)
  (let ([s (symbol->string sym)])
    (if (and (> (string-length s) 6) (string=? (substring s 0 6) "core__"))
        (string->symbol (substring s 6 (string-length s)))
        sym)))

;; (ok DATUM) or the diag lines of read-x on text. Always gives a
;; value, so a check-equal! against it can't pass on an empty result.
(define (fragment read-x text)
  (let-values ([(v diags) (read-fragment read-x text)])
    (if v (list 'ok (term->datum v)) (map diag->line diags))))

;; The value (raw, not a datum) of read-x on text, or 'failed.
(define (fragment-value read-x text)
  (let-values ([(v diags) (read-fragment read-x text)])
    (or v 'failed)))

(define (at col message)
  (list (format "<fragment>:1:~a: error: ~a" col message)))

;; read-x on text gives the diag (at col message), and on good gives
;; (ok datum): the valid twin.
(define (reject name read-x text col message good datum)
  (check-equal! (string-append name ": rejected") (at col message) (fragment read-x text))
  (check-equal! (string-append name ": twin") (list 'ok datum) (fragment read-x good)))

;; The diag lines of a file text, read as path "t"; (ok) when it
;; reads; (both DIAGS) if it ever gives a file and diags (a bug).
(define (file-lines text)
  (let-values ([(v diags) (read-core-text "t" text)])
    (if v
        (if (null? diags) '(ok) (list 'both diags))
        (map diag->line diags))))

(define (lines . xs) (apply string-append (map (lambda (x) (string-append x "\n")) xs)))

(define format-line "(vhc_core 1)")

(define header-on "(header \"main\" \"M\" (flags 0 () ()) () () #t)")

(define header-off "(header \"main\" \"M\" (flags 0 () ()) () () #f)")

(define int-type "(tcon (e \"ghc-internal\" \"GHC.Internal.Prim\" \"Int#\"))")

(define (extid occ)
  (format "(extid (e \"main\" \"N\" ~s) ~a int vanilla)" occ int-type))

;;; Pass fixtures

(define-values (header-file header-diags)
  (read-core-file "tests/core/sexp/pass/header.vcore"))

(check-equal! "header.vcore: no diags" '() (map diag->line header-diags))
(check! "header.vcore: read" (cf:vcore? header-file))

(let* ([h (cf:vcore-header header-file)]
       [flags (core:header-flags h)]
       [deps (core:header-deps h)]
       [exports (core:header-exports h)])
  (check-equal! "header: unit and module" '("main" "Header")
                (list (core:header-unit h) (core:header-module h)))
  (check-equal! "header: flags" '(1 ("-fspecialise") ("-funbox-strict-fields"))
                (list (core:flags-level flags) (core:flags-on flags)
                      (core:flags-off flags)))
  (check-equal! "header: dep strings"
                '(("base" "Data.List") ("ghc-internal" "GHC.Internal.Base")
                  ("main" "Header.Util"))
                (map (lambda (d) (list (core:dep-unit d) (core:dep-module d))) deps))
  (check-equal! "header: exports"
                '((#t "main" "Header" "T") (#f "main" "Header" "f"))
                (map (lambda (x)
                       (let ([n (core:export-name x)])
                         (list (core:nstc? (core:export-ns x)) (core:e-unit n)
                               (core:e-module n) (core:e-occ n))))
                     exports))
  (check-equal! "header: externals" #f (core:header-externals h))
  (check-equal! "header.vcore: no other entries" '()
                (append (cf:vcore-extids header-file) (cf:vcore-binds header-file))))

(define-values (ext-file ext-diags)
  (read-core-file "tests/core/sexp/pass/externals-types.vcore"))

(check-equal! "externals-types.vcore: no diags" '() (map diag->line ext-diags))

(define extids (if ext-file (cf:vcore-extids ext-file) '()))

(check-equal! "externals-types: extid occs, in file order"
              '("id" "unsafeCoerce#" "$p1Ord" "+#" "realWorld#" "lits" "I#" "unboxedPair"
                "unboxedSum")
              (map (lambda (x) (core:e-occ (core:extid-name x))) extids))
(check-equal! "externals-types: header externals" #t
              (core:header-externals (cf:vcore-header ext-file)))
(check-equal! "externals-types: kinds"
              '(vanilla vanilla classop primop vanilla vanilla worker vanilla vanilla)
              (map (lambda (x) (term->datum (core:extid-kind x))) extids))
(check-equal! "externals-types: reps"
              '(lifted lifted lifted lifted zero lifted lifted (tuple (lifted int))
                (sum (word lifted word)))
              (map (lambda (x) (term->datum (core:extid-rep x))) extids))

;; The co of unsafeCoerce#: its role, left and right.
(let* ([t (core:extid-type (cadr extids))]
       [inner (core:forall-body (core:forall-body t))]
       [cobndr (core:forall-bndr inner)]
       [arrow-type (core:forall-body inner)]
       [co (core:tcast-co (core:arrow-res arrow-type))])
  (check-equal! "co: role" #t (core:representational? (core:co-role co)))
  (check-equal! "co: left" '(tv (l "a" 0)) (term->datum (core:co-left co)))
  (check-equal! "co: right" '(tv (l "b" 1)) (term->datum (core:co-right co)))
  (check-equal! "cobndr: name and serial" '("co" 2)
                (let ([n (core:cobndr-name cobndr)])
                  (list (core:l-occ n) (core:l-serial n)))))

;; The e name of the first extid: its strings.
(let ([n (core:extid-name (car extids))])
  (check-equal! "e: unit, module, occ" '("ghc-internal" "GHC.Internal.Base" "id")
                (list (core:e-unit n) (core:e-module n) (core:e-occ n))))

;; d with every (e "ghc-internal" MODULE OCC) cut to the symbol OCC.
(define (short d)
  (cond
    [(and (pair? d) (eq? (car d) 'e) (equal? (cadr d) "ghc-internal"))
     (string->symbol (cadddr d))]
    [(pair? d) (map short d)]
    [else d]))

(check-equal! "externals-types: lits"
              '(forall (tybndr (l "f" 0) (arrow tt many (tcon Type ()) (tcon Type ())))
                       specified
                       (forall (tybndr (l "m" 1) (tcon Multiplicity ())) specified
                               (arrow ct many (tcon KnownNat ((tnum 42)))
                                      (arrow tt (mult (tv (l "m" 1)))
                                             (tapp (tv (l "f" 0))
                                                   (tcon Proxy ((tcon Symbol ())
                                                                (tstr "a\n\xe9;"))))
                                             (arrow tt one
                                                    (tcon Proxy ((tcon Char ())
                                                                 (tchar 955)))
                                                    (tcon Proxy ((tcon Bool ())
                                                                 (tprom True ()))))))))
              (short (term->datum (core:extid-type (list-ref extids 5)))))

;;; Interning

;; The file at path, or #f.
(define (file-at path)
  (let-values ([(v d) (read-core-file path)]) v))

(define ext-path "tests/core/sexp/pass/externals-types.vcore")

(define (extid-unit x) (core:e-unit (core:extid-name x)))

(let* ([file (file-at ext-path)]
       [xs (cf:vcore-extids file)])
  (check! "intern: UNIT shared across entries"
          (eq? (extid-unit (car xs)) (extid-unit (cadr xs))))
  (check! "intern: MODULE shared with the header's dep"
          (eq? (core:e-module (core:extid-name (car xs)))
               (core:dep-module (car (core:header-deps (cf:vcore-header file)))))))

(let* ([file (parameterize ([current-intern-names? #f]) (file-at ext-path))]
       [xs (cf:vcore-extids file)])
  (check! "intern off: equal strings, not shared"
          (let ([a (extid-unit (car xs))]
                [b (extid-unit (cadr xs))])
            (and (string=? a b) (not (eq? a b))))))

;;; Names

(check-equal! "name: e" '(ok (e "u" "M" "x"))
              (fragment read-name "(e \"u\" \"M\" \"x\")"))
(check-equal! "name: l, any serial" '(ok (l "x" 7)) (fragment read-name "(l \"x\" 7)"))
(reject "name: too few fields" read-name "(e \"u\" \"M\")" 11 "too few fields in e"
        "(e \"u\" \"M\" \"x\")" '(e "u" "M" "x"))
(reject "name: too many fields" read-name "(l \"x\" 1 2)" 10 "too many fields in l"
        "(l \"x\" 1)" '(l "x" 1))
(reject "name: a string where an int is expected" read-name "(l \"x\" \"1\")" 8
        "expected an integer" "(l \"x\" 1)" '(l "x" 1))
(reject "name: unknown head" read-name "(n \"x\" 1)" 1 "expected a NAME, found n"
        "(l \"x\" 1)" '(l "x" 1))
(reject "name: a symbol" read-name "x" 1 "expected a NAME" "(l \"x\" 1)" '(l "x" 1))

;;; Reps

(for-each (lambda (r)
            (check-equal! (format "rep: ~a" r) (list 'ok r)
                          (fragment read-rep (symbol->string r))))
          '(lifted unlifted int int8 int16 int32 int64 word word8 word16 word32 word64
                   addr float double zero))

(check-equal! "rep: tuple" '(ok (tuple (int (tuple (zero)) (sum (word lifted)))))
              (fragment read-rep "(tuple int (tuple zero) (sum word lifted))"))
(reject "rep: empty tuple" read-rep "(tuple)" 1 "tuple needs at least one REP"
        "(tuple zero)" '(tuple (zero)))
(reject "rep: empty sum" read-rep "(sum)" 1 "sum needs at least one REP"
        "(sum word)" '(sum (word)))
(reject "rep: empty tuple inside" read-rep "(tuple int (tuple))" 12
        "tuple needs at least one REP" "(tuple int (tuple zero))"
        '(tuple (int (tuple (zero)))))
(reject "rep: a type head" read-rep "(tcon (e \"u\" \"M\" \"T\"))" 1
        "expected a REP, found tcon" "(tuple int)" '(tuple (int)))
(reject "rep: unknown symbol" read-rep "int128" 1 "expected a REP, found int128"
        "int64" 'int64)
(reject "rep: all digits" read-rep "8" 1 "expected a REP, found 8" "int8" 'int8)
(reject "rep: a string" read-rep "\"int\"" 1 "expected a REP" "int" 'int)
(reject "rep: tuple, space before )" read-rep "(tuple int )" 11 "space before )"
        "(tuple int)" '(tuple (int)))

;;; Types

(define tv-a "(tv (l \"a\" 0))")

(check-equal! "ty: tv" '(ok (tv (l "a" 0))) (fragment read-ty tv-a))
(check-equal! "ty: tapp" '(ok (tapp (tv (l "a" 0)) (tv (l "a" 0))))
              (fragment read-ty (format "(tapp ~a ~a)" tv-a tv-a)))
(check-equal! "ty: tcon, no args" '(ok (tcon (e "u" "M" "T") ()))
              (fragment read-ty "(tcon (e \"u\" \"M\" \"T\"))"))
(check-equal! "ty: tcon, two args" '(ok (tcon (e "u" "M" "T") ((tnum 1) (tstr "s"))))
              (fragment read-ty "(tcon (e \"u\" \"M\" \"T\") (tnum 1) (tstr \"s\"))"))
(check-equal! "ty: tprom" '(ok (tprom (e "u" "M" "K") ((tchar 97))))
              (fragment read-ty "(tprom (e \"u\" \"M\" \"K\") (tchar 97))"))
(check-equal! "ty: arrow, every flag"
              '((ok (arrow tt many (tnum 0) (tnum 1)))
                (ok (arrow tc one (tnum 0) (tnum 1)))
                (ok (arrow ct (mult (tnum 2)) (tnum 0) (tnum 1)))
                (ok (arrow cc many (tnum 0) (tnum 1))))
              (map (lambda (s) (fragment read-ty s))
                   '("(arrow tt many (tnum 0) (tnum 1))"
                     "(arrow tc one (tnum 0) (tnum 1))"
                     "(arrow ct (mult (tnum 2)) (tnum 0) (tnum 1))"
                     "(arrow cc many (tnum 0) (tnum 1))")))
(check-equal! "ty: forall, every vis"
              '((ok (forall (tybndr (l "a" 0) (tnum 0)) required (tnum 1)))
                (ok (forall (tybndr (l "a" 0) (tnum 0)) specified (tnum 1)))
                (ok (forall (cobndr (l "c" 0) (tnum 0)) inferred (tnum 1))))
              (map (lambda (s) (fragment read-ty s))
                   '("(forall (tybndr (l \"a\" 0) (tnum 0)) required (tnum 1))"
                     "(forall (tybndr (l \"a\" 0) (tnum 0)) specified (tnum 1))"
                     "(forall (cobndr (l \"c\" 0) (tnum 0)) inferred (tnum 1))")))
(check-equal! "ty: tcast and tco"
              '(ok (tcast (tnum 0)
                          (co phantom (tnum 1) (tco (co nominal (tnum 2) (tnum 3))))))
              (fragment read-ty (string-append "(tcast (tnum 0) (co phantom (tnum 1) "
                                           "(tco (co nominal (tnum 2) (tnum 3)))))")))
(check-equal! "ty: tnum, big" '(ok (tnum 18446744073709551616))
              (fragment read-ty "(tnum 18446744073709551616)"))
(check-equal! "ty: tchar, max" '(ok (tchar 1114111)) (fragment read-ty "(tchar 1114111)"))
(check-equal! "ty: tchar, a surrogate is fine" '(ok (tchar 55296))
              (fragment read-ty "(tchar 55296)"))

(reject "ty: tnum < 0" read-ty "(tnum -1)" 1 "tnum needs N >= 0" "(tnum 0)" '(tnum 0))
(reject "ty: tchar too big" read-ty "(tchar 1114112)" 1
        "tchar needs a code in 0..#x10ffff" "(tchar 1114111)" '(tchar 1114111))
(reject "ty: tchar < 0" read-ty "(tchar -1)" 1 "tchar needs a code in 0..#x10ffff"
        "(tchar 0)" '(tchar 0))
(reject "ty: a string where an int is expected" read-ty "(tnum \"1\")" 7
        "expected an integer" "(tnum 1)" '(tnum 1))
(reject "ty: unknown head" read-ty "(tfun (tnum 1))" 1 "expected a TYPE, found tfun"
        "(tco (co nominal (tnum 1) (tnum 1)))" '(tco (co nominal (tnum 1) (tnum 1))))
(reject "ty: all-digit head" read-ty "(1 (tnum 1))" 1 "expected a TYPE, found 1"
        "(tnum 1)" '(tnum 1))
(reject "ty: a REP" read-ty "lifted" 1 "expected a TYPE" "(tnum 1)" '(tnum 1))
(reject "ty: too few fields" read-ty "(tapp (tnum 1))" 15 "too few fields in tapp"
        "(tapp (tnum 1) (tnum 2))" '(tapp (tnum 1) (tnum 2)))
(reject "ty: too many fields" read-ty "(tv (l \"a\" 0) (l \"b\" 1))" 15
        "too many fields in tv" tv-a '(tv (l "a" 0)))
(reject "ty: bad flag" read-ty "(arrow t many (tnum 0) (tnum 1))" 8
        "expected a FLAG, found t" "(arrow tt many (tnum 0) (tnum 1))"
        '(arrow tt many (tnum 0) (tnum 1)))
(reject "ty: bad mult" read-ty "(arrow tt (one) (tnum 0) (tnum 1))" 11
        "expected a MULT, found one" "(arrow tt one (tnum 0) (tnum 1))"
        '(arrow tt one (tnum 0) (tnum 1)))
(reject "ty: bad mult symbol" read-ty "(arrow tt mult (tnum 0) (tnum 1))" 11
        "expected a MULT, found mult" "(arrow tt one (tnum 0) (tnum 1))"
        '(arrow tt one (tnum 0) (tnum 1)))
(reject "ty: bad vis" read-ty "(forall (tybndr (l \"a\" 0) (tnum 0)) visible (tnum 1))" 37
        "expected a VIS, found visible"
        "(forall (tybndr (l \"a\" 0) (tnum 0)) required (tnum 1))"
        '(forall (tybndr (l "a" 0) (tnum 0)) required (tnum 1)))
(reject "ty: forall of an id" read-ty
        (format "(forall (id (l \"x\" 0) ~a int #f) required (tnum 1))" int-type) 1
        "forall needs a tybndr or cobndr"
        "(forall (cobndr (l \"x\" 0) (tnum 0)) required (tnum 1))"
        '(forall (cobndr (l "x" 0) (tnum 0)) required (tnum 1)))

;;; Coercions

(check-equal! "co: every role"
              '((ok (co nominal (tnum 0) (tnum 1)))
                (ok (co representational (tnum 0) (tnum 1)))
                (ok (co phantom (tnum 0) (tnum 1))))
              (map (lambda (r) (fragment read-co (format "(co ~a (tnum 0) (tnum 1))" r)))
                   '(nominal representational phantom)))
(let ([co (fragment-value read-co "(co nominal (tnum 0) (tnum 1))")])
  (check-equal! "co: left and right, by accessor" '((tnum 0) (tnum 1))
                (list (term->datum (core:co-left co)) (term->datum (core:co-right co)))))
(reject "co: bad role" read-co "(co rep (tnum 0) (tnum 1))" 5 "expected a ROLE, found rep"
        "(co nominal (tnum 0) (tnum 1))" '(co nominal (tnum 0) (tnum 1)))
(reject "co: too few fields" read-co "(co nominal (tnum 0))" 21 "too few fields in co"
        "(co nominal (tnum 0) (tnum 1))" '(co nominal (tnum 0) (tnum 1)))

;;; Binders

(check-equal! "bndr: id"
              (list 'ok (list 'id '(l "x" 0)
                              (term->datum (fragment-value read-ty int-type))
                              'int #f))
              (fragment read-bndr (format "(id (l \"x\" 0) ~a int #f)" int-type)))
(reject "bndr: id, e name" read-bndr "(id (e \"main\" \"M\" \"f\") (tnum 0) lifted #f)" 5
        "a local binder must be an l name" "(id (l \"f\" 0) (tnum 0) lifted #f)"
        '(id (l "f" 0) (tnum 0) lifted #f))
(reject "bndr: tybndr, e name" read-bndr "(tybndr (e \"u\" \"M\" \"a\") (tnum 0))" 9
        "a local binder must be an l name" "(tybndr (l \"a\" 0) (tnum 0))"
        '(tybndr (l "a" 0) (tnum 0)))
(reject "bndr: cobndr, e name" read-bndr "(cobndr (e \"u\" \"M\" \"c\") (tnum 0))" 9
        "a local binder must be an l name" "(cobndr (l \"c\" 0) (tnum 0))"
        '(cobndr (l "c" 0) (tnum 0)))
(reject "bndr: forall binder, e name" read-ty
        "(forall (tybndr (e \"u\" \"M\" \"a\") (tnum 0)) required (tnum 1))" 17
        "a local binder must be an l name"
        "(forall (tybndr (l \"a\" 0) (tnum 0)) required (tnum 1))"
        '(forall (tybndr (l "a" 0) (tnum 0)) required (tnum 1)))
(check-equal! "bndr: tybndr" '(ok (tybndr (l "a" 0) (tnum 0)))
              (fragment read-bndr "(tybndr (l \"a\" 0) (tnum 0))"))
(check-equal! "bndr: cobndr" '(ok (cobndr (l "c" 0) (tnum 0)))
              (fragment read-bndr "(cobndr (l \"c\" 0) (tnum 0))"))
(check-equal! "bndr: id with an INFO"
              '(ok (id (l "x" 0) (tnum 0) lifted
                       (info (pragma inline always #f funlike) nounf)))
              (fragment read-bndr
                        (string-append "(id (l \"x\" 0) (tnum 0) lifted "
                                       "(info (pragma inline always #f funlike) nounf))")))
(reject "bndr: INFO is not a form" read-bndr "(id (l \"x\" 0) (tnum 0) lifted #t)" 31
        "expected an INFO" "(id (l \"x\" 0) (tnum 0) lifted #f)"
        '(id (l "x" 0) (tnum 0) lifted #f))
(reject "bndr: unknown head" read-bndr "(var (l \"x\" 0))" 1 "expected a BNDR, found var"
        "(tybndr (l \"x\" 0) (tnum 0))" '(tybndr (l "x" 0) (tnum 0)))
(reject "bndr: too few fields" read-bndr "(id (l \"x\" 0) (tnum 0) lifted)" 30
        "too few fields in id"
        "(id (l \"x\" 0) (tnum 0) lifted #f)" '(id (l "x" 0) (tnum 0) lifted #f))

;;; Serials

;; The k-th l binder of an entry has serial k; e binders and references
;; don't count; a forall in a binder's type counts after the binder.
(check-equal! "serial: nested forall in an id's type"
              '(ok (id (l "f" 0)
                       (forall (tybndr (l "a" 1) (tnum 0)) specified
                               (forall (tybndr (l "b" 2) (tv (l "a" 1))) specified
                                       (tv (l "b" 2))))
                       lifted #f))
              (fragment read-bndr
                    (string-append
                     "(id (l \"f\" 0) (forall (tybndr (l \"a\" 1) (tnum 0)) specified "
                     "(forall (tybndr (l \"b\" 2) (tv (l \"a\" 1))) specified "
                     "(tv (l \"b\" 2)))) lifted #f)")))
(check-equal! "serial: a top-level e binder is not counted" '(ok)
              (file-lines
               (lines format-line header-off
                      (string-append
                       "(nonrec (id (e \"main\" \"M\" \"f\") (forall (tybndr (l \"a\" 0) "
                       "(tnum 0)) specified (tnum 1)) lifted #f) "
                       "(var (e \"u\" \"M\" \"g\")))"))))
(check-equal! "serial: references don't count"
              '(ok (forall (tybndr (l "a" 0) (tv (l "z" 5))) specified
                           (forall (tybndr (l "b" 1) (tnum 0)) specified (tv (l "a" 0)))))
              (fragment read-ty
                    (string-append
                     "(forall (tybndr (l \"a\" 0) (tv (l \"z\" 5))) specified "
                     "(forall (tybndr (l \"b\" 1) (tnum 0)) specified "
                     "(tv (l \"a\" 0))))")))
(reject "serial: first is not 0" read-ty
        "(forall (tybndr (l \"a\" 1) (tnum 0)) required (tnum 1))" 24
        "serial 1, expected 0"
        "(forall (tybndr (l \"a\" 0) (tnum 0)) required (tnum 1))"
        '(forall (tybndr (l "a" 0) (tnum 0)) required (tnum 1)))
(reject "serial: repeated" read-ty
        (string-append "(forall (tybndr (l \"a\" 0) (tnum 0)) required "
                       "(forall (tybndr (l \"b\" 0) (tnum 0)) required (tnum 1)))")
        69 "serial 0, expected 1"
        (string-append "(forall (tybndr (l \"a\" 0) (tnum 0)) required "
                       "(forall (tybndr (l \"b\" 1) (tnum 0)) required (tnum 1)))")
        '(forall (tybndr (l "a" 0) (tnum 0)) required
                 (forall (tybndr (l "b" 1) (tnum 0)) required (tnum 1))))

;; Each entry starts again at 0.
(define (poly-extid occ)
  (format "(extid (e \"m\" \"N\" ~s) (forall (tybndr (l \"a\" 0) ~a) required ~a) ~a)"
          occ int-type int-type "lifted vanilla"))

(check-equal! "serial: per entry" '(ok)
              (file-lines (lines format-line header-on
                                 (poly-extid "a") (poly-extid "b"))))

;;; Header and its parts

(check-equal! "dep" '(ok (dep "u" "M")) (fragment read-dep "(dep \"u\" \"M\")"))
(reject "dep: too few fields" read-dep "(dep \"u\")" 9 "too few fields in dep"
        "(dep \"u\" \"M\")" '(dep "u" "M"))
(reject "dep: too many fields" read-dep "(dep \"u\" \"M\" \"x\")" 14
        "too many fields in dep" "(dep \"u\" \"M\")" '(dep "u" "M"))
(check-equal! "export: every ns"
              '((ok (export nsvar (e "u" "M" "x"))) (ok (export nsdata (e "u" "M" "x")))
                (ok (export nstc (e "u" "M" "x"))) (ok (export nsfield (e "u" "M" "x"))))
              (map (lambda (ns)
                     (fragment read-export
                               (format "(export ~a (e \"u\" \"M\" \"x\"))" ns)))
                   '(nsvar nsdata nstc nsfield)))
(reject "export: bad ns" read-export "(export nsfun (e \"u\" \"M\" \"x\"))" 9
        "expected an NS, found nsfun" "(export nsvar (e \"u\" \"M\" \"x\"))"
        '(export nsvar (e "u" "M" "x")))
(check-equal! "flags" '(ok (flags 2 ("-fa" "-fb") ()))
              (fragment read-flags "(flags 2 (\"-fa\" \"-fb\") ())"))
(reject "flags: level 3" read-flags "(flags 3 () ())" 1 "the level must be 0, 1 or 2"
        "(flags 0 () ())" '(flags 0 () ()))
(reject "flags: list space before )" read-flags "(flags 0 (\"-fa\" ) ())" 16
        "space before )" "(flags 0 (\"-fa\") ())" '(flags 0 ("-fa") ()))
(reject "flags: list not closed" read-flags "(flags 0 (\"-fa\"" 16 "expected )"
        "(flags 0 (\"-fa\") ())" '(flags 0 ("-fa") ()))
(reject "header: a bool where a list is expected" read-header
        "(header \"main\" \"M\" (flags 0 () ()) #f () #t)" 36 "expected ("
        "(header \"main\" \"M\" (flags 0 () ()) () () #t)"
        '(header "main" "M" (flags 0 () ()) () () #t))
(check-equal! "format" '(ok (vhc_core 1)) (fragment read-format "(vhc_core 1)"))

;;; extid

(check-equal! "extid: every kind"
              '((ok (extid (e "u" "M" "x") (tnum 0) lifted vanilla))
                (ok (extid (e "u" "M" "x") (tnum 0) lifted worker))
                (ok (extid (e "u" "M" "x") (tnum 0) lifted primop))
                (ok (extid (e "u" "M" "x") (tnum 0) lifted classop)))
              (map (lambda (k)
                     (fragment read-extid
                           (format "(extid (e \"u\" \"M\" \"x\") (tnum 0) lifted ~a)" k)))
                   '(vanilla worker primop classop)))
(reject "extid: bad kind" read-extid
        "(extid (e \"u\" \"M\" \"x\") (tnum 0) lifted dfun)" 40
        "expected an IDKIND, found dfun"
        "(extid (e \"u\" \"M\" \"x\") (tnum 0) lifted worker)"
        '(extid (e "u" "M" "x") (tnum 0) lifted worker))
(reject "fragment: text after" read-rep "int int" 5 "text after the entry" "int" 'int)

;;; Files

(check-equal! "file: format and header" '(ok) (file-lines (lines format-line header-off)))
(check-equal! "file: externals" '(ok)
              (file-lines (lines format-line header-on (extid "a") (extid "b"))))

(check-equal! "file: empty" '("t:1:1: error: empty file: expected the format line")
              (file-lines ""))
(check-equal! "file: no header" '("t:2:1: error: missing the header")
              (file-lines (lines format-line)))
(check-equal! "file: bad version stops the file"
              '("t:1:11: error: unsupported format version 2 (expected 1)")
              (file-lines (lines "(vhc_core 2)" "(foo)" "(bar)")))
(check-equal! "file: bad format head stops the file"
              '("t:1:1: error: expected the format line (vhc_core 1)")
              (file-lines (lines header-on format-line "(foo)")))
(check-equal! "file: bad line 1 stops the file" '("t:1:1: error: empty line")
              (file-lines (lines "" format-line "(foo)")))
(check-equal! "file: unknown head" '("t:3:1: error: expected an entry, found foo")
              (file-lines (lines format-line header-on "(foo 1)")))
(check-equal! "file: all-digit head" '("t:3:1: error: expected an entry, found 12")
              (file-lines (lines format-line header-on "(12 1)")))
(check-equal! "file: an entry that is no form" '("t:3:1: error: expected (")
              (file-lines (lines format-line header-on "extid")))
(check-equal! "file: header not on line 2"
              '("t:2:1: error: expected the header, found extid"
                "t:3:1: error: the header must be line 2")
              (file-lines (lines format-line (extid "a") header-on)))
(check-equal! "file: unknown head on line 2"
              '("t:2:1: error: expected the header, found foo")
              (file-lines (lines format-line "(foo)")))
;; The header is kept only when its whole line reads: text after it
;; leaves the EXTERNALS check off, so the extid gets no diag.
(check-equal! "file: header with text after it"
              (list (format "t:2:~a: error: text after the entry"
                            (+ (string-length header-off) 2)))
              (file-lines (lines format-line (string-append header-off " x")
                                 (extid "a"))))
(check-equal! "file: header with text after it, twin"
              '("t:3:1: error: extid entry, but the header's EXTERNALS is #f")
              (file-lines (lines format-line header-off (extid "a"))))
(check-equal! "file: header twice" '("t:3:1: error: the header must be line 2")
              (file-lines (lines format-line header-on header-on)))
(check-equal! "file: format line again" '("t:3:1: error: the format line must be line 1")
              (file-lines (lines format-line header-on format-line)))
(check-equal! "file: extid with EXTERNALS #f"
              '("t:3:1: error: extid entry, but the header's EXTERNALS is #f")
              (file-lines (lines format-line header-off (extid "a"))))
(check-equal! "file: a bad header turns the externals check off"
              '("t:2:42: error: expected #t or #f")
              (file-lines (lines format-line
                                 "(header \"main\" \"M\" (flags 0 () ()) () () x)"
                                 (extid "a"))))
(check-equal! "file: section order"
              '("t:4:1: error: data entry after an extid (§6.1 order)")
              (file-lines (lines format-line header-on (extid "a") "(data)")))
(check-equal! "file: unsupported entries (for now)"
              '("t:3:1: error: data entries are not supported yet"
                "t:4:1: error: fexport entries are not supported yet")
              (file-lines (lines format-line header-on "(data)" "(fexport)")))

;; One diag per bad entry; reading goes on at the next line.
(check-equal! "file: one diag per entry, then the next line"
              (list "t:3:1: error: expected an entry, found foo"
                    (format "t:5:~a: error: expected a REP, found int9"
                            (+ 28 (string-length int-type))))
              (file-lines (lines format-line header-on "(foo (bar))" (extid "a")
                                 (format "(extid (e \"main\" \"N\" \"b\") ~a ~a)"
                                         int-type "int9 vanilla")
                                 (extid "c"))))

;; At most max-diags diags.
(check-equal! "file: max-diags" 20 max-diags)
(check-equal! "file: capped at 20"
              (map (lambda (n) (format "t:~a:1: error: expected an entry, found foo" n))
                   (map (lambda (i) (+ i 3)) (iota 20)))
              (file-lines (apply lines format-line header-on (make-list 25 "(foo)"))))
(check-equal! "file: 19 bad, all reported" 19
              (length (file-lines (apply lines format-line header-on
                                         (make-list 19 "(foo)")))))
(check-equal! "file: line problems count too"
              '("t:3:1: error: empty line"
                "t:4:3: error: CR character: lines end with LF only")
              (file-lines (lines format-line header-on "" "ab\r")))

;; The externals list of a good file, in order.
(let-values ([(v d) (read-core-text "t" (lines format-line header-on
                                               (extid "a") (extid "b")))])
  (check-equal! "file: extids in order" '("a" "b")
                (map (lambda (x) (core:e-occ (core:extid-name x))) (cf:vcore-extids v))))

;;; Helpers for expressions

;; The column (1-based) where part first shows up in text.
(define (col-of text part)
  (let ([n (string-length text)]
        [k (string-length part)])
    (let loop ([i 0])
      (cond
        [(> (+ i k) n) (error 'col-of "not found" part)]
        [(string=? (substring text i (+ i k)) part) (+ i 1)]
        [else (loop (+ i 1))]))))

;; The column of N in the first name in text, a (l OCC N) with one
;; digit N.
(define (serial-at text name)
  (+ (col-of text name) (- (string-length name) 2)))

;; The strings, joined.
(define (cat . xs) (apply string-append xs))

;; An id binder (l occ n) of type (tnum 0), and its datum.
(define (lid occ n) (format "(id (l ~s ~a) (tnum 0) lifted #f)" occ n))

(define (lid-datum occ n) (list 'id (list 'l occ n) '(tnum 0) 'lifted #f))

(define (lvar occ n) (format "(var (l ~s ~a))" occ n))

(define (lvar-datum occ n) (list 'var (list 'l occ n)))

(define ext-f "(var (e \"u\" \"M\" \"f\"))")

(define ext-f-datum '(var (e "u" "M" "f")))

;;; Literals

;; Each integer REP with its range.
(define num-ranges
  (list (list 'int (- (expt 2 63)) (- (expt 2 63) 1))
        (list 'int8 -128 127)
        (list 'int16 -32768 32767)
        (list 'int32 (- (expt 2 31)) (- (expt 2 31) 1))
        (list 'int64 (- (expt 2 63)) (- (expt 2 63) 1))
        (list 'word 0 (- (expt 2 64) 1))
        (list 'word8 0 255)
        (list 'word16 0 65535)
        (list 'word32 0 (- (expt 2 32) 1))
        (list 'word64 0 (- (expt 2 64) 1))))

(for-each
 (lambda (r)
   (let ([rep (car r)]
         [lo (cadr r)]
         [hi (caddr r)])
     (define (text n) (format "(num ~a ~a)" rep n))
     (check-equal! (format "lit: ~a min" rep) (list 'ok (list 'num rep lo))
                   (fragment read-literal (text lo)))
     (check-equal! (format "lit: ~a max" rep) (list 'ok (list 'num rep hi))
                   (fragment read-literal (text hi)))
     (reject (format "lit: ~a below min" rep) read-literal (text (- lo 1)) 1
             (format "num value out of range for ~a" rep) (text lo) (list 'num rep lo))
     (reject (format "lit: ~a above max" rep) read-literal (text (+ hi 1)) 1
             (format "num value out of range for ~a" rep) (text hi) (list 'num rep hi))
     (reject (format "lit: ~a fraction" rep) read-literal (text "1/2") 1
             (format "num value for ~a must be an integer" rep) (text 1)
             (list 'num rep 1))))
 num-ranges)

(check-equal! "lit: float and double take any rational"
              '((ok (num float 1/3)) (ok (num float -7))
                (ok (num double -123456789012345678901234567891/1024))
                (ok (num double 18446744073709551616)))
              (map (lambda (s) (fragment read-literal s))
                   '("(num float 1/3)" "(num float -7)"
                     "(num double -123456789012345678901234567891/1024)"
                     "(num double 18446744073709551616)")))
(let ([v (core:num-value (fragment-value read-literal "(num double -1/3)"))])
  (check-equal! "lit: num value is exact" '(#t -1/3) (list (exact? v) v)))
(for-each (lambda (r)
            (reject (format "lit: num of ~a" r) read-literal (format "(num ~a 0)" r) 1
                    "num needs an int, word, float or double REP" "(num word 0)"
                    '(num word 0)))
          '("lifted" "unlifted" "addr" "zero" "(tuple int)" "(sum word)"))
(reject "lit: num, flonum" read-literal "(num double 1.5)" 13 "a flonum is not allowed"
        "(num double 3/2)" '(num double 3/2))
(reject "lit: num, not lowest terms" read-literal "(num double 2/4)" 13
        "fraction not in lowest terms" "(num double 1/2)" '(num double 1/2))

(check-equal! "lit: bignat" '((ok (bignat 0)) (ok (bignat 18446744073709551616)))
              (list (fragment read-literal "(bignat 0)")
                    (fragment read-literal "(bignat 18446744073709551616)")))
(reject "lit: bignat < 0" read-literal "(bignat -1)" 1 "bignat needs N >= 0" "(bignat 0)"
        '(bignat 0))
(check-equal! "lit: char" '((ok (char 0)) (ok (char 1114111)) (ok (char 55296)))
              (map (lambda (s) (fragment read-literal s))
                   '("(char 0)" "(char 1114111)" "(char 55296)")))
(reject "lit: char too big" read-literal "(char 1114112)" 1
        "char needs a code in 0..#x10ffff" "(char 1114111)" '(char 1114111))
(reject "lit: char < 0" read-literal "(char -1)" 1 "char needs a code in 0..#x10ffff"
        "(char 0)" '(char 0))
(check-equal! "lit: string" (list 'ok (list 'string (bytevector 0 104 255)))
              (fragment read-literal "(string #vu8(0 104 255))"))
(check-equal! "lit: empty string" (list 'ok (list 'string (bytevector)))
              (fragment read-literal "(string #vu8())"))
(reject "lit: string of a string" read-literal "(string \"hi\")" 9 "expected #vu8("
        "(string #vu8(104 105))" (list 'string (bytevector 104 105)))
(check-equal! "lit: nulladdr" '(ok nulladdr) (fragment read-literal "nulladdr"))
(check-equal! "lit: label, every fod"
              '((ok (label "foo" isfunction)) (ok (label "bar" isdata)))
              (list (fragment read-literal "(label \"foo\" isfunction)")
                    (fragment read-literal "(label \"bar\" isdata)")))
(reject "lit: bad fod" read-literal "(label \"foo\" isfun)" 14
        "expected a FOD, found isfun"
        "(label \"foo\" isfunction)" '(label "foo" isfunction))
(reject "lit: nulladdr as a form" read-literal "(nulladdr)" 1
        "expected a LITERAL, found nulladdr" "nulladdr" 'nulladdr)
(reject "lit: unknown symbol" read-literal "null" 1 "expected a LITERAL, found null"
        "nulladdr" 'nulladdr)
(reject "lit: a type head" read-literal "(tnum 1)" 1 "expected a LITERAL, found tnum"
        "(bignat 1)" '(bignat 1))

;;; Expressions

(check-equal! "expr: var" (list 'ok (lvar-datum "x" 0)) (fragment read-expr (lvar "x" 0)))
(check-equal! "expr: lit" '(ok (lit (char 97))) (fragment read-expr "(lit (char 97))"))
(check-equal! "expr: app, spliced args"
              (list 'ok (list 'app ext-f-datum
                              (list (lvar-datum "x" 0) '(tyarg (tnum 0))
                                    '(coarg (co nominal (tnum 0) (tnum 0))))))
              (fragment read-expr
                        (cat "(app " ext-f " " (lvar "x" 0) " (tyarg (tnum 0)) "
                             "(coarg (co nominal (tnum 0) (tnum 0))))")))
(check-equal! "expr: app, head is a lam"
              (list 'ok (list 'app (list 'lam (list (lid-datum "x" 0)) (lvar-datum "x" 0))
                              (list ext-f-datum)))
              (fragment read-expr
                        (cat "(app (lam (" (lid "x" 0) ") " (lvar "x" 0) ") "
                             ext-f ")")))
(check-equal! "expr: lam"
              (list 'ok (list 'lam (list '(tybndr (l "a" 0) (tnum 0)) (lid-datum "x" 1))
                              (lvar-datum "x" 1)))
              (fragment read-expr
                        (cat "(lam ((tybndr (l \"a\" 0) (tnum 0)) " (lid "x" 1) ") "
                             (lvar "x" 1) ")")))
(check-equal! "expr: lam, body is an app of a lam"
              (list 'ok (list 'lam (list (lid-datum "x" 0))
                              (list 'app
                                    (list 'lam (list (lid-datum "y" 1)) (lvar-datum "y" 1))
                                    (list (lvar-datum "x" 0)))))
              (fragment read-expr
                        (cat "(lam (" (lid "x" 0) ") (app (lam (" (lid "y" 1) ") "
                             (lvar "y" 1) ") " (lvar "x" 0) "))")))
(check-equal! "expr: let nonrec"
              (list 'ok (list 'let (list 'nonrec (lid-datum "x" 0) '(lit nulladdr))
                              (lvar-datum "x" 0)))
              (fragment read-expr
                        (cat "(let (nonrec " (lid "x" 0) " (lit nulladdr)) "
                             (lvar "x" 0) ")")))
(check-equal! "expr: let rec, spliced defs"
              (let ([def-f (list 'def (lid-datum "f" 0) (lvar-datum "g" 1))]
                    [def-g (list 'def (lid-datum "g" 1) (lvar-datum "f" 0))])
                (list 'ok (list 'let (list 'rec (list def-f def-g)) (lvar-datum "f" 0))))
              (fragment read-expr
                        (cat "(let (rec (def " (lid "f" 0) " " (lvar "g" 1) ") (def "
                             (lid "g" 1) " " (lvar "f" 0) ")) " (lvar "f" 0) ")")))
(check-equal! "expr: case, every ALTCON"
              (list 'ok (list 'case ext-f-datum (lid-datum "w" 0) '(tnum 1)
                              (list (list 'alt 'default '() (lvar-datum "w" 0))
                                    (list 'alt '(acon (e "u" "M" "K"))
                                          (list (lid-datum "a" 1)) (lvar-datum "a" 1))
                                    (list 'alt '(alit (char 97)) '()
                                          (lvar-datum "w" 0)))))
              (fragment read-expr
                        (cat "(case " ext-f " " (lid "w" 0) " (tnum 1) ("
                             "(alt default () " (lvar "w" 0) ") "
                             "(alt (acon (e \"u\" \"M\" \"K\")) (" (lid "a" 1) ") "
                             (lvar "a" 1) ") "
                             "(alt (alit (char 97)) () " (lvar "w" 0) ")))")))
(check-equal! "expr: case, no alternatives"
              (list 'ok (list 'case ext-f-datum (lid-datum "w" 0) '(tnum 1) '()))
              (fragment read-expr (cat "(case " ext-f " " (lid "w" 0) " (tnum 1) ())")))
(check-equal! "expr: cast"
              (list 'ok (list 'cast ext-f-datum '(co representational (tnum 0) (tnum 1))))
              (fragment read-expr
                        (cat "(cast " ext-f " (co representational (tnum 0) (tnum 1)))")))
(check-equal! "expr: tyarg and coarg"
              '((ok (tyarg (tnum 0))) (ok (coarg (co phantom (tnum 0) (tnum 1)))))
              (list (fragment read-expr "(tyarg (tnum 0))")
                    (fragment read-expr "(coarg (co phantom (tnum 0) (tnum 1)))")))
(check-equal! "expr: fcall, every CONV, SAFETY and TARGET"
              '((ok (fcall ccall safe (static "sin" #t) #f (tnum 0)))
                (ok (fcall capi unsafe (static "abs" #f) "stdlib.h" (tnum 0)))
                (ok (fcall primcall interruptible dynamic #f (tnum 0))))
              (map (lambda (s) (fragment read-expr s))
                   '("(fcall ccall safe (static \"sin\" #t) #f (tnum 0))"
                     "(fcall capi unsafe (static \"abs\" #f) \"stdlib.h\" (tnum 0))"
                     "(fcall primcall interruptible dynamic #f (tnum 0))")))
(let ([e (fragment-value read-expr "(fcall capi safe dynamic \"h.h\" (tnum 0))")])
  (check-equal! "expr: fcall header, by accessor" "h.h" (core:fcall-header e)))

;; Shape rules.
(let ([one (cat "(app " ext-f " " ext-f ")")])
  (reject "expr: app with no argument" read-expr (cat "(app " ext-f ")") 1
          "app needs at least one argument" one
          (list 'app ext-f-datum (list ext-f-datum))))
(reject "expr: app head is an app" read-expr
        (cat "(app (app " ext-f " " (lvar "x" 0) ") " (lvar "y" 1) ")") 1
        "the head of an app must not be an app"
        (cat "(app " ext-f " " (lvar "x" 0) " " (lvar "y" 1) ")")
        (list 'app ext-f-datum (list (lvar-datum "x" 0) (lvar-datum "y" 1))))
(let ([bad (cat "(lam (" (lid "x" 0) ") (app " (lvar "x" 0) "))")])
  (reject "expr: app with no argument, inside a lam" read-expr bad (col-of bad "(app")
          "app needs at least one argument"
          (cat "(lam (" (lid "x" 0) ") (app " (lvar "x" 0) " " (lvar "x" 0) "))")
          (list 'lam (list (lid-datum "x" 0))
                (list 'app (lvar-datum "x" 0) (list (lvar-datum "x" 0))))))
(let ([bad (cat "(app " ext-f " (app (app " ext-f " " ext-f ") " ext-f "))")])
  (reject "expr: app head is an app, as an argument" read-expr bad (col-of bad "(app (app")
          "the head of an app must not be an app"
          (cat "(app " ext-f " (app " ext-f " " ext-f " " ext-f "))")
          (list 'app ext-f-datum
                (list (list 'app ext-f-datum (list ext-f-datum ext-f-datum))))))
(reject "expr: lam with no binder" read-expr (cat "(lam () " ext-f ")") 1
        "lam needs at least one binder"
        (cat "(lam (" (lid "x" 0) ") " ext-f ")")
        (list 'lam (list (lid-datum "x" 0)) ext-f-datum))
(reject "expr: lam body is a lam" read-expr
        (cat "(lam (" (lid "x" 0) ") (lam (" (lid "y" 1) ") " (lvar "x" 0) "))") 1
        "the body of a lam must not be a lam"
        (cat "(lam (" (lid "x" 0) " " (lid "y" 1) ") " (lvar "x" 0) ")")
        (list 'lam (list (lid-datum "x" 0) (lid-datum "y" 1)) (lvar-datum "x" 0)))
(let ([bad (cat "(let (nonrec " (lid "f" 0) " (lam () " ext-f ")) " ext-f ")")])
  (reject "expr: lam with no binder, in a let" read-expr bad (col-of bad "(lam")
          "lam needs at least one binder"
          (cat "(let (nonrec " (lid "f" 0) " " ext-f ") " ext-f ")")
          (list 'let (list 'nonrec (lid-datum "f" 0) ext-f-datum) ext-f-datum)))

;; A type where an EXPR is expected.
(reject "expr: a type head" read-expr "(tcon (e \"u\" \"M\" \"T\"))" 1
        "expected an EXPR, found tcon" "(tyarg (tcon (e \"u\" \"M\" \"T\")))"
        '(tyarg (tcon (e "u" "M" "T") ())))
(let ([bad (cat "(app " ext-f " (tv (l \"a\" 0)))")])
  (reject "expr: a type head as an argument" read-expr bad (col-of bad "(tv")
          "expected an EXPR, found tv"
          (cat "(app " ext-f " (tyarg (tv (l \"a\" 0))))")
          (list 'app ext-f-datum (list '(tyarg (tv (l "a" 0)))))))
(reject "expr: a symbol" read-expr "default" 1 "expected an EXPR" ext-f ext-f-datum)
(reject "expr: unknown head" read-expr "(lambda () (var (e \"u\" \"M\" \"f\")))" 1
        "expected an EXPR, found lambda" ext-f ext-f-datum)
(reject "expr: too few fields in case" read-expr
        (cat "(case " ext-f " " (lid "w" 0) " (tnum 1))")
        (+ (string-length (cat "(case " ext-f " " (lid "w" 0) " (tnum 1)")) 1)
        "too few fields in case"
        (cat "(case " ext-f " " (lid "w" 0) " (tnum 1) ())")
        (list 'case ext-f-datum (lid-datum "w" 0) '(tnum 1) '()))
(reject "expr: bad CONV" read-expr "(fcall stdcall safe dynamic #f (tnum 0))" 8
        "expected a CONV, found stdcall" "(fcall ccall safe dynamic #f (tnum 0))"
        '(fcall ccall safe dynamic #f (tnum 0)))
(reject "expr: bad SAFETY" read-expr "(fcall ccall pure dynamic #f (tnum 0))" 14
        "expected a SAFETY, found pure" "(fcall ccall unsafe dynamic #f (tnum 0))"
        '(fcall ccall unsafe dynamic #f (tnum 0)))
(reject "expr: dynamic as a form" read-expr "(fcall ccall safe (dynamic) #f (tnum 0))" 19
        "expected a TARGET, found dynamic" "(fcall ccall safe dynamic #f (tnum 0))"
        '(fcall ccall safe dynamic #f (tnum 0)))
(reject "expr: static ISFUN not a bool" read-expr
        "(fcall ccall safe (static \"f\" 1) #f (tnum 0))" 31 "expected #t or #f"
        "(fcall ccall safe (static \"f\" #t) #f (tnum 0))"
        '(fcall ccall safe (static "f" #t) #f (tnum 0)))
(reject "expr: HEADER not a string" read-expr "(fcall capi safe dynamic h (tnum 0))" 26
        "expected a string" "(fcall capi safe dynamic \"h\" (tnum 0))"
        '(fcall capi safe dynamic "h" (tnum 0)))
(reject "alt: bad ALTCON" read-alt (cat "(alt dflt () " ext-f ")") 6
        "expected an ALTCON, found dflt" (cat "(alt default () " ext-f ")")
        (list 'alt 'default '() ext-f-datum))
(reject "alt: default as a form" read-alt (cat "(alt (default) () " ext-f ")") 6
        "expected an ALTCON, found default" (cat "(alt default () " ext-f ")")
        (list 'alt 'default '() ext-f-datum))
(reject "altcon: acon of a literal" read-altcon "(acon (char 1))" 7
        "expected a NAME, found char"
        "(alit (char 1))" '(alit (char 1)))

;;; Bindings

(define def-f (cat "(def " (lid "f" 0) " " ext-f ")"))

(define def-f-datum (list 'def (lid-datum "f" 0) ext-f-datum))

(check-equal! "bind: rec of one def" (list 'ok (list 'rec (list def-f-datum)))
              (fragment read-bind (cat "(rec " def-f ")")))
(reject "bind: empty rec" read-bind "(rec)" 1 "rec needs at least one def"
        (cat "(rec " def-f ")") (list 'rec (list def-f-datum)))
(reject "bind: rec of a nonrec" read-bind
        (cat "(rec (nonrec " (lid "f" 0) " " ext-f "))") 6
        "expected a def, found nonrec" (cat "(rec " def-f ")")
        (list 'rec (list def-f-datum)))
(reject "bind: unknown head" read-bind (cat "(let " def-f ")") 1
        "expected a BIND, found let" (cat "(rec " def-f ")")
        (list 'rec (list def-f-datum)))
(reject "def: too many fields" read-def
        (cat "(def " (lid "f" 0) " " ext-f " " ext-f ")")
        (+ (string-length (cat "(def " (lid "f" 0) " " ext-f)) 2)
        "too many fields in def" def-f def-f-datum)

;;; Info

(define unf-x (cat "(unfolding srcuser #t unfnever " ext-f ")"))

(define unf-x-datum (list 'unfolding 'srcuser #t 'unfnever ext-f-datum))

(check-equal! "info: every SPEC"
              '((ok (pragma inline always #f funlike))
                (ok (pragma inlinable always #f funlike))
                (ok (pragma noinline always #f funlike))
                (ok (pragma opaque always #f funlike))
                (ok (pragma nopragma always #f conlike)))
              (map (lambda (s) (fragment read-pragma s))
                   '("(pragma inline always #f funlike)"
                     "(pragma inlinable always #f funlike)"
                     "(pragma noinline always #f funlike)"
                     "(pragma opaque always #f funlike)"
                     "(pragma nopragma always #f conlike)")))
(check-equal! "info: every ACT"
              '((ok always) (ok never) (ok final) (ok (before 2)) (ok (after 0)))
              (map (lambda (s) (fragment read-activation s))
                   '("always" "never" "final" "(before 2)" "(after 0)")))
(check-equal! "info: SAT" '(ok (pragma inline always 3 funlike))
              (fragment read-pragma "(pragma inline always 3 funlike)"))
(check-equal! "info: every SRC and GUIDANCE"
              (map (lambda (x) (list 'ok (append (list 'unfolding) x (list ext-f-datum))))
                   '((srcuser #t (unfwhen 2 #t #f))
                     (srcsystem #f (unfifargs (1 -2 3) 4 5))
                     (srccompulsory #t unfnever)
                     (srcuser #t (unfifargs () 0 0))))
              (map (lambda (s) (fragment read-unfolding (format s ext-f)))
                   '("(unfolding srcuser #t (unfwhen 2 #t #f) ~a)"
                     "(unfolding srcsystem #f (unfifargs (1 -2 3) 4 5) ~a)"
                     "(unfolding srccompulsory #t unfnever ~a)"
                     "(unfolding srcuser #t (unfifargs () 0 0) ~a)")))
(check-equal! "info: dfun"
              (list 'ok (list 'dfun '((tybndr (l "a" 0) (tnum 0))) '(e "u" "M" "C:D")
                              (list '(tyarg (tv (l "a" 0))) ext-f-datum)))
              (fragment read-unfolding
                        (cat "(dfun ((tybndr (l \"a\" 0) (tnum 0))) "
                             "(e \"u\" \"M\" \"C:D\") ((tyarg (tv (l \"a\" 0))) "
                             ext-f "))")))
(check-equal! "info: nounf" '(ok nounf) (fragment read-unfolding "nounf"))
(check-equal! "info: pragma and unfolding"
              (list 'ok (list 'info '(pragma noinline (after 1) #f funlike) unf-x-datum))
              (fragment read-info
                        (cat "(info (pragma noinline (after 1) #f funlike) " unf-x ")")))

;; The defaults print as #f.
(reject "info: (info #f nounf)" read-info "(info #f nounf)" 1
        "(info #f nounf) is not canonical: write #f"
        (cat "(info #f " unf-x ")") (list 'info #f unf-x-datum))
(check-equal! "info: a pragma and nounf is fine"
              '(ok (info (pragma inline always #f funlike) nounf))
              (fragment read-info "(info (pragma inline always #f funlike) nounf)"))
(let ([bad "(id (l \"x\" 0) (tnum 0) lifted (info #f nounf))"])
  (reject "info: (info #f nounf) in an id" read-bndr bad (col-of bad "(info")
          "(info #f nounf) is not canonical: write #f"
          "(id (l \"x\" 0) (tnum 0) lifted #f)" '(id (l "x" 0) (tnum 0) lifted #f)))
(reject "info: the default pragma" read-pragma "(pragma nopragma always #f funlike)" 1
        "the default pragma is not canonical: write #f"
        "(pragma inline always #f funlike)" '(pragma inline always #f funlike))
(check-equal! "info: one field off the default pragma is fine"
              '((ok (pragma nopragma never #f funlike))
                (ok (pragma nopragma always 0 funlike))
                (ok (pragma nopragma always #f conlike)))
              (map (lambda (s) (fragment read-pragma s))
                   '("(pragma nopragma never #f funlike)"
                     "(pragma nopragma always 0 funlike)"
                     "(pragma nopragma always #f conlike)")))
(reject "info: the default pragma in an info" read-info
        "(info (pragma nopragma always #f funlike) nounf)" 7
        "the default pragma is not canonical: write #f"
        "(info (pragma nopragma final #f funlike) nounf)"
        '(info (pragma nopragma final #f funlike) nounf))

(reject "info: bad SPEC" read-pragma "(pragma inline_always always #f funlike)" 9
        "expected an inline SPEC, found inline_always" "(pragma inline always #f funlike)"
        '(pragma inline always #f funlike))
(reject "info: bad ACT" read-activation "sometimes" 1 "expected an ACT, found sometimes"
        "never" 'never)
(reject "info: always as a form" read-activation "(always)" 1
        "expected an ACT, found always" "always" 'always)
(reject "info: before with no phase" read-activation "(before)" 8
        "too few fields in before"
        "(before 1)" '(before 1))
(reject "info: after with two phases" read-activation "(after 1 2)" 10
        "too many fields in after" "(after 1)" '(after 1))
(reject "info: SAT not an int" read-pragma "(pragma inline always #t funlike)" 23
        "expected an integer" "(pragma inline always 1 funlike)"
        '(pragma inline always 1 funlike))
(reject "info: bad MATCH" read-pragma "(pragma inline always #f fun)" 26
        "expected a MATCH, found fun" "(pragma inline always #f funlike)"
        '(pragma inline always #f funlike))
(reject "info: bad SRC" read-unfolding (cat "(unfolding vanilla #t unfnever " ext-f ")")
        12 "expected a SRC, found vanilla" unf-x unf-x-datum)
(reject "info: unfnever as a form" read-unfolding
        (cat "(unfolding srcuser #t (unfnever) " ext-f ")") 23
        "expected a GUIDANCE, found unfnever" unf-x unf-x-datum)
(reject "info: unfifargs discounts not a list" read-guidance "(unfifargs 1 2 3)" 12
        "expected (" "(unfifargs (1) 2 3)" '(unfifargs (1) 2 3))
(reject "info: bad UNFOLDING" read-unfolding "(stable srcuser)" 1
        "expected an UNFOLDING, found stable" "nounf" 'nounf)
(reject "info: nounf as a form" read-unfolding "(nounf)" 1
        "expected an UNFOLDING, found nounf" "nounf" 'nounf)
(reject "info: bad head" read-info "(idinfo #f nounf)" 1 "expected an INFO, found idinfo"
        (cat "(info #f " unf-x ")") (list 'info #f unf-x-datum))

;;; Rules and spec requests

(define rule-text
  (cat "(rule \"r\" (before 1) (e \"u\" \"M\" \"f\") (" (lid "x" 0) ") ("
       (lvar "x" 0) ") " (lvar "x" 0) " #t #f)"))

(check-equal! "rule"
              (list 'ok (list 'rule "r" '(before 1) '(e "u" "M" "f")
                              (list (lid-datum "x" 0)) (list (lvar-datum "x" 0))
                              (lvar-datum "x" 0) #t #f))
              (fragment read-rule rule-text))
(let ([r (fragment-value read-rule rule-text)])
  (check-equal! "rule: name, auto, orphan by accessor" '("r" #t #f)
                (list (core:rule-name r) (core:rule-auto r) (core:rule-orphan r))))
(reject "rule: too few fields" read-rule
        (cat "(rule \"r\" always (e \"u\" \"M\" \"f\") () () " ext-f " #f)")
        (+ (string-length (cat "(rule \"r\" always (e \"u\" \"M\" \"f\") () () "
                               ext-f " #f"))
           1)
        "too few fields in rule"
        (cat "(rule \"r\" always (e \"u\" \"M\" \"f\") () () " ext-f " #f #f)")
        (list 'rule "r" 'always '(e "u" "M" "f") '() '() ext-f-datum #f #f))

(define spec-text
  (cat "(spec (e \"u\" \"M\" \"f\") (" (lid "x" 0) ") (app " ext-f " " (lvar "x" 0)
       ") (pragma inline always #f funlike) (e \"main\" \"N\" \"$sf\"))"))

(check-equal! "spec"
              (list 'ok (list 'spec '(e "u" "M" "f") (list (lid-datum "x" 0))
                              (list 'app ext-f-datum (list (lvar-datum "x" 0)))
                              '(pragma inline always #f funlike) '(e "main" "N" "$sf")))
              (fragment read-spec spec-text))
(let ([bad (cat "(spec (e \"u\" \"M\" \"f\") () " ext-f
                " (pragma nopragma always #f funlike) (e \"main\" \"N\" \"$sf\"))")])
  (reject "spec: the default pragma" read-spec bad (col-of bad "(pragma")
          "the default pragma is not canonical: write #f"
          (cat "(spec (e \"u\" \"M\" \"f\") () " ext-f " #f (e \"main\" \"N\" \"$sf\"))")
          (list 'spec '(e "u" "M" "f") '() ext-f-datum #f '(e "main" "N" "$sf"))))

;;; Serials through every binder

;; lam binders.
(let ([bad (cat "(lam (" (lid "x" 0) " " (lid "y" 2) ") " (lvar "x" 0) ")")])
  (reject "serial: lam binders" read-expr bad (serial-at bad "(l \"y\" 2)")
          "serial 2, expected 1"
          (cat "(lam (" (lid "x" 0) " " (lid "y" 1) ") " (lvar "x" 0) ")")
          (list 'lam (list (lid-datum "x" 0) (lid-datum "y" 1)) (lvar-datum "x" 0))))

;; A let binder counts after the lam's.
(let ([bad (cat "(lam (" (lid "x" 0) ") (let (nonrec " (lid "y" 0) " "
                (lvar "x" 0) ") " (lvar "y" 0) "))")])
  (reject "serial: let binder" read-expr bad (serial-at bad "(l \"y\" 0)")
          "serial 0, expected 1"
          (cat "(lam (" (lid "x" 0) ") (let (nonrec " (lid "y" 1) " "
               (lvar "x" 0) ") " (lvar "y" 1) "))")
          (list 'lam (list (lid-datum "x" 0))
                (list 'let (list 'nonrec (lid-datum "y" 1) (lvar-datum "x" 0))
                      (lvar-datum "y" 1)))))

;; The case binder comes after the scrutinee's binders.
(let ([bad (cat "(case (app (lam (" (lid "x" 0) ") " (lvar "x" 0) ") " ext-f ") "
                (lid "w" 0) " (tnum 0) ())")])
  (reject "serial: case binder" read-expr bad (serial-at bad "(l \"w\" 0)")
          "serial 0, expected 1"
          (cat "(case (app (lam (" (lid "x" 0) ") " (lvar "x" 0) ") " ext-f ") "
               (lid "w" 1) " (tnum 0) ())")
          (list 'case (list 'app (list 'lam (list (lid-datum "x" 0)) (lvar-datum "x" 0))
                            (list ext-f-datum))
                (lid-datum "w" 1) '(tnum 0) '())))

;; Alternative binders go on across alternatives.
(let ([bad (cat "(case " ext-f " " (lid "w" 0) " (tnum 0) ("
                "(alt (acon (e \"u\" \"M\" \"K\")) (" (lid "a" 1) ") " (lvar "a" 1) ") "
                "(alt (acon (e \"u\" \"M\" \"L\")) (" (lid "b" 1) ") " (lvar "b" 1)
                ")))")])
  (reject "serial: alternative binders" read-expr bad (serial-at bad "(l \"b\" 1)")
          "serial 1, expected 2"
          (cat "(case " ext-f " " (lid "w" 0) " (tnum 0) ("
               "(alt (acon (e \"u\" \"M\" \"K\")) (" (lid "a" 1) ") " (lvar "a" 1) ") "
               "(alt (acon (e \"u\" \"M\" \"L\")) (" (lid "b" 2) ") " (lvar "b" 2) ")))")
          (list 'case ext-f-datum (lid-datum "w" 0) '(tnum 0)
                (list (list 'alt '(acon (e "u" "M" "K")) (list (lid-datum "a" 1))
                            (lvar-datum "a" 1))
                      (list 'alt '(acon (e "u" "M" "L")) (list (lid-datum "b" 2))
                            (lvar-datum "b" 2))))))

;; A nested forall in a lam binder's type counts after the binder and
;; before the next binder.
(define forall-binders
  (cat "(lam ((id (l \"f\" 0) (forall (tybndr (l \"a\" 1) (tnum 0)) specified "
       "(forall (tybndr (l \"b\" 2) (tv (l \"a\" 1))) specified (tv (l \"b\" 2)))) "
       "lifted #f) " (lid "x" 3) ") " (lvar "x" 3) ")"))

(check-equal! "serial: nested forall in a lam binder's type"
              (let ([f '(id (l "f" 0)
                            (forall (tybndr (l "a" 1) (tnum 0)) specified
                                    (forall (tybndr (l "b" 2) (tv (l "a" 1))) specified
                                            (tv (l "b" 2))))
                            lifted #f)])
                (list 'ok (list 'lam (list f (lid-datum "x" 3)) (lvar-datum "x" 3))))
              (fragment read-expr forall-binders))
(let ([bad (cat "(lam ((id (l \"f\" 0) (forall (tybndr (l \"a\" 1) (tnum 0)) specified "
                "(tnum 0)) lifted #f) " (lid "x" 1) ") " (lvar "x" 1) ")")])
  (reject "serial: the binder after a forall" read-expr bad (serial-at bad "(l \"x\" 1)")
          "serial 1, expected 2"
          (cat "(lam ((id (l \"f\" 0) (forall (tybndr (l \"a\" 1) (tnum 0)) specified "
               "(tnum 0)) lifted #f) " (lid "x" 2) ") " (lvar "x" 2) ")")
          (list 'lam (list '(id (l "f" 0)
                                (forall (tybndr (l "a" 1) (tnum 0)) specified (tnum 0))
                                lifted #f)
                           (lid-datum "x" 2))
                (lvar-datum "x" 2))))

;; Unfolding binders count after the binder they belong to.
(let ([bad (cat "(id (l \"f\" 0) (tnum 0) lifted (info #f (unfolding srcuser #t "
                "unfnever (lam (" (lid "x" 0) ") " (lvar "x" 0) "))))")])
  (reject "serial: unfolding binders" read-bndr bad (serial-at bad "(l \"x\" 0)")
          "serial 0, expected 1"
          (cat "(id (l \"f\" 0) (tnum 0) lifted (info #f (unfolding srcuser #t "
               "unfnever (lam (" (lid "x" 1) ") " (lvar "x" 1) "))))")
          (list 'id '(l "f" 0) '(tnum 0) 'lifted
                (list 'info #f
                      (list 'unfolding 'srcuser #t 'unfnever
                            (list 'lam (list (lid-datum "x" 1)) (lvar-datum "x" 1)))))))

;; dfun binders of a top-level binder, which is not counted.
(define (dfun-entry n)
  (cat "(nonrec (id (e \"main\" \"M\" \"$fD\") (tnum 0) lifted (info #f (dfun "
       "((tybndr (l \"a\" " (number->string n) ") (tnum 0))) "
       "(e \"u\" \"M\" \"C:D\") ()))) "
       ext-f ")"))

(check-equal! "serial: dfun binders"
              (list (format "t:3:~a: error: serial 1, expected 0"
                            (serial-at (dfun-entry 1) "(l \"a\" 1)")))
              (file-lines (lines format-line header-off (dfun-entry 1))))
(check-equal! "serial: dfun binders, twin" '(ok)
              (file-lines (lines format-line header-off (dfun-entry 0))))

;; rule binders.
(let ([bad (cat "(rule \"r\" always (e \"u\" \"M\" \"f\") (" (lid "x" 0) " "
                (lid "y" 0) ") () " (lvar "x" 0) " #f #f)")])
  (reject "serial: rule binders" read-rule bad (serial-at bad "(l \"y\" 0)")
          "serial 0, expected 1"
          (cat "(rule \"r\" always (e \"u\" \"M\" \"f\") (" (lid "x" 0) " "
               (lid "y" 1) ") () " (lvar "x" 0) " #f #f)")
          (list 'rule "r" 'always '(e "u" "M" "f")
                (list (lid-datum "x" 0) (lid-datum "y" 1)) '() (lvar-datum "x" 0) #f #f)))

;; spec binders, then the call's.
(let ([bad (cat "(spec (e \"u\" \"M\" \"f\") (" (lid "x" 0) ") (let (nonrec "
                (lid "d" 0) " " ext-f ") " (lvar "d" 0) ") #f (e \"u\" \"M\" \"$sf\"))")])
  (reject "serial: spec binders" read-spec bad (serial-at bad "(l \"d\" 0)")
          "serial 0, expected 1"
          (cat "(spec (e \"u\" \"M\" \"f\") (" (lid "x" 0) ") (let (nonrec "
               (lid "d" 1) " " ext-f ") " (lvar "d" 1) ") #f (e \"u\" \"M\" \"$sf\"))")
          (list 'spec '(e "u" "M" "f") (list (lid-datum "x" 0))
                (list 'let (list 'nonrec (lid-datum "d" 1) ext-f-datum) (lvar-datum "d" 1))
                #f '(e "u" "M" "$sf"))))

;;; Binding, rule and spec entries

(define (top occ) (format "(id (e \"main\" \"M\" ~s) (tnum 0) lifted #f)" occ))

(define nonrec-entry (cat "(nonrec " (top "a") " " ext-f ")"))

(define rec-entry
  (cat "(rec (def " (top "b") " (lam (" (lid "x" 0) ") " (lvar "x" 0) ")) (def "
       (top "c") " (lam (" (lid "x" 1) ") " (lvar "x" 1) ")))"))

(define rule-entry
  (cat "(rule \"r\" always (e \"main\" \"M\" \"a\") () () " ext-f " #f #f)"))

(define spec-entry
  (cat "(spec (e \"u\" \"M\" \"f\") () " ext-f " #f (e \"main\" \"M\" \"$sf\"))"))

(let-values ([(v d) (read-core-text "t" (lines format-line header-off nonrec-entry
                                               rec-entry rule-entry rule-entry
                                               spec-entry))])
  (check-equal! "entries: no diags" '() (map diag->line d))
  (check-equal! "entries: binds in order" '(nonrec rec)
                (map (lambda (b) (car (term->datum b))) (cf:vcore-binds v)))
  (check-equal! "entries: rules and specs" '(2 1)
                (list (length (cf:vcore-rules v)) (length (cf:vcore-specs v)))))
(check-equal! "entries: serials go on across defs"
              (list (format "t:3:~a: error: serial 0, expected 1"
                            (+ (col-of rec-entry "(l \"x\" 1)") 7)))
              (file-lines (lines format-line header-off
                                 (cat "(rec (def " (top "b") " (lam (" (lid "x" 0) ") "
                                      (lvar "x" 0) ")) (def " (top "c") " (lam ("
                                      (lid "x" 0) ") " (lvar "x" 0) ")))"))))
(check-equal! "entries: an empty rec" '("t:3:1: error: rec needs at least one def")
              (file-lines (lines format-line header-off "(rec)")))
(check-equal! "entries: a rule after a spec"
              '("t:4:1: error: rule entry after a spec entry (§6.1 order)")
              (file-lines (lines format-line header-off spec-entry rule-entry)))
(check-equal! "entries: a binding after a rule"
              '("t:4:1: error: nonrec entry after a rule (§6.1 order)")
              (file-lines (lines format-line header-off rule-entry nonrec-entry)))
(check-equal! "entries: an extid after a binding"
              '("t:4:1: error: extid entry after a binding (§6.1 order)")
              (file-lines (lines format-line header-on nonrec-entry (extid "a"))))
(check-equal! "entries: an expression is no entry"
              '("t:3:1: error: expected an entry, found app")
              (file-lines (lines format-line header-off
                                 (cat "(app " ext-f " " ext-f ")"))))

;;; Kinds of names

(check-equal! "names: a top-level nonrec binder must be an e name"
              '("t:3:13: error: a top-level binder must be an e name")
              (file-lines (lines format-line header-off
                                 (cat "(nonrec " (lid "a" 0) " " ext-f ")"))))
(check-equal! "names: a top-level def binder must be an e name"
              '("t:3:15: error: a top-level binder must be an e name")
              (file-lines (lines format-line header-off
                                 (cat "(rec (def " (lid "a" 0) " " ext-f "))"))))
(check-equal! "names: top-level binders, twin" '(ok)
              (file-lines (lines format-line header-off nonrec-entry rec-entry)))
(let ([bad (cat "(let (nonrec (id (e \"main\" \"M\" \"y\") (tnum 0) lifted #f) " ext-f ") "
                ext-f ")")])
  (reject "names: a let binder must be an l name" read-expr bad (col-of bad "(e \"main")
          "a local binder must be an l name"
          (cat "(let (nonrec " (lid "y" 0) " " ext-f ") " ext-f ")")
          (list 'let (list 'nonrec (lid-datum "y" 0) ext-f-datum) ext-f-datum)))
(let ([bad (cat "(nonrec (id (e \"main\" \"M\" \"y\") (tnum 0) lifted #f) " ext-f ")")])
  (reject "names: read-bind reads a local BIND" read-bind bad 13
          "a local binder must be an l name"
          (cat "(nonrec " (lid "y" 0) " " ext-f ")")
          (list 'nonrec (lid-datum "y" 0) ext-f-datum)))
(reject "names: the HEAD of a rule must be an e name" read-rule
        (cat "(rule \"r\" always (l \"f\" 0) () () " ext-f " #f #f)") 18
        "the HEAD of a rule must be an e name"
        (cat "(rule \"r\" always (e \"u\" \"M\" \"f\") () () " ext-f " #f #f)")
        (list 'rule "r" 'always '(e "u" "M" "f") '() '() ext-f-datum #f #f))
(let ([bad (cat "(rule \"r\" always (e \"u\" \"M\" \"f\") ((id (e \"u\" \"M\" \"x\") "
                "(tnum 0) lifted #f)) () " ext-f " #f #f)")])
  (reject "names: a rule binder must be an l name" read-rule bad
          (col-of bad "(e \"u\" \"M\" \"x")
          "a local binder must be an l name"
          (cat "(rule \"r\" always (e \"u\" \"M\" \"f\") (" (lid "x" 0) ") () " ext-f
               " #f #f)")
          (list 'rule "r" 'always '(e "u" "M" "f") (list (lid-datum "x" 0)) '() ext-f-datum
                #f #f)))
(reject "names: the HEAD of a spec must be an e name" read-spec
        (cat "(spec (l \"f\" 0) () " ext-f " #f (e \"u\" \"M\" \"$sf\"))") 7
        "the HEAD of a spec must be an e name"
        (cat "(spec (e \"u\" \"M\" \"f\") () " ext-f " #f (e \"u\" \"M\" \"$sf\"))")
        (list 'spec '(e "u" "M" "f") '() ext-f-datum #f '(e "u" "M" "$sf")))

;;; Pass fixtures

;; The fixture name in tests/core/sexp/pass/, read, after checking it
;; has no diags.
(define (pass-file name)
  (let-values ([(v d) (read-core-file (cat "tests/core/sexp/pass/" name))])
    (check-equal! (cat name ": no diags") '() (map diag->line d))
    v))

;; The occs of the top-level binders of a file.
(define (bind-occs file)
  (apply append
         (map (lambda (b)
                (map (lambda (bndr) (core:e-occ (core:id-name bndr)))
                     (if (core:nonrec? b)
                         (list (core:nonrec-bndr b))
                         (map core:def-bndr (core:rec-defs b)))))
              (cf:vcore-binds file))))

(let ([file (pass-file "exprs.vcore")])
  (check-equal! "exprs.vcore: binders"
                '("plus" "isZero" "twice" "even" "odd" "spin" "castTo" "seven" "sinD"
                  "absI" "callPtr" "prim")
                (bind-occs file))
  (check-equal! "exprs.vcore: the rec entry" #t
                (core:rec? (list-ref (cf:vcore-binds file) 3))))

(let* ([file (pass-file "literals.vcore")]
       [lits (map core:nonrec-rhs (cf:vcore-binds file))])
  (check-equal! "literals.vcore: binders" 31 (length lits))
  (check-equal! "literals.vcore: a float value" 1/2
                (core:num-value (core:lit-lit (car (core:app-args (list-ref lits 16)))))))

(let* ([file (pass-file "info.vcore")]
       [infos (map (lambda (b) (core:id-info (core:nonrec-bndr b)))
                   (cf:vcore-binds file))])
  (check-equal! "info.vcore: binders"
                '("f" "g" "h" "k" "m" "n" "p" "q" "r" "s" "t" "$fEqList")
                (bind-occs file))
  (check-equal! "info.vcore: f's info"
                (list '(pragma inline always #f funlike)
                      (list 'unfolding 'srcuser #t '(unfwhen 1 #f #t)
                            (list 'lam
                                  (list (list 'id '(l "x" 0)
                                              '(tcon (e "ghc-internal" "GHC.Internal.Types"
                                                        "Int")
                                                     ())
                                              'lifted #f))
                                  '(var (l "x" 0)))))
                (let ([i (car infos)])
                  (list (term->datum (core:info-pragma i))
                        (term->datum (core:info-unfolding i)))))
  (check-equal! "info.vcore: $fEqList's dfun binders" 2
                (length (core:dfun-bndrs (core:info-unfolding (list-ref infos 11))))))

(let ([file (pass-file "rules.vcore")])
  (check-equal! "rules.vcore: rule names" '("plus/zero" "map/id")
                (map core:rule-name (cf:vcore-rules file)))
  (check-equal! "rules.vcore: spec copies" '("$s$elem1" "$s$elem2")
                (map (lambda (s) (core:e-occ (core:spec-name s))) (cf:vcore-specs file)))
  (check-equal! "rules.vcore: spec pragmas" '(#f (pragma inline (after 1) #f funlike))
                (map (lambda (s) (term->datum (core:spec-pragma s)))
                     (cf:vcore-specs file))))

;;; read-core-file raises on i/o

(check-equal! "read-core-file: a missing file raises" 'raised
              (guard (c [(i/o-error? c) 'raised])
                (read-core-file "build/test-core-read/no-such-file.vcore")
                'returned))

;;; No clash with Chez

(check-equal! "exports that (chezscheme) also exports" '()
              (let ([chez (library-exports '(chezscheme))])
                (filter (lambda (n) (memq n chez)) (library-exports '(vhc core read)))))
