;;; Tests for (vhc core read), T02 part: the format line, the header,
;;; names, reps, types, coercions, binders and extid entries, the
;;; serial check, and the file loop (spec §6.1, D163).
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
(check-equal! "bndr: id, e name" '(ok (id (e "main" "M" "f") (tnum 0) lifted #f))
              (fragment read-bndr "(id (e \"main\" \"M\" \"f\") (tnum 0) lifted #f)"))
(check-equal! "bndr: tybndr" '(ok (tybndr (l "a" 0) (tnum 0)))
              (fragment read-bndr "(tybndr (l \"a\" 0) (tnum 0))"))
(check-equal! "bndr: cobndr" '(ok (cobndr (l "c" 0) (tnum 0)))
              (fragment read-bndr "(cobndr (l \"c\" 0) (tnum 0))"))
(reject "bndr: INFO not #f" read-bndr
        "(id (l \"x\" 0) (tnum 0) lifted (info #f nounf))" 31
        "INFO other than #f is not supported yet"
        "(id (l \"x\" 0) (tnum 0) lifted #f)" '(id (l "x" 0) (tnum 0) lifted #f))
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
(check-equal! "serial: an e binder is not counted"
              '(ok (id (e "main" "M" "f")
                       (forall (tybndr (l "a" 0) (tnum 0)) specified (tnum 1))
                       lifted #f))
              (fragment read-bndr
                    (string-append
                     "(id (e \"main\" \"M\" \"f\") (forall (tybndr (l \"a\" 0) (tnum 0)) "
                     "specified (tnum 1)) lifted #f)")))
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
                "t:4:1: error: nonrec entries are not supported yet")
              (file-lines (lines format-line header-on "(data)" "(nonrec)")))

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

;;; read-core-file raises on i/o

(check-equal! "read-core-file: a missing file raises" 'raised
              (guard (c [(i/o-error? c) 'raised])
                (read-core-file "build/test-core-read/no-such-file.vcore")
                'returned))

;;; No clash with Chez

(check-equal! "exports that (chezscheme) also exports" '()
              (let ([chez (library-exports '(chezscheme))])
                (filter (lambda (n) (memq n chez)) (library-exports '(vhc core read)))))
