;;; Tests for (checker header): import sets with positions, one diag
;;; per bad header, and the headers of our own libraries.
(import (chezscheme) (tests harness) (vhc std)
        (only (ychr runtime) ground?)
        (checker read)
        (checker header)
        (prefix (ychr ground-types sx) sx:)
        (prefix (ychr ground-types scope) scope:)
        (prefix (ychr ground-types check_diag) diag:))

;;; Helpers

;; Reads and parses text as the file t.sls. Returns the header (or #f)
;; and the diags. The text must read.
(define (parse text)
  (let-values ([(s diags) (read-library "t.sls" text)])
    (unless (and s (null? diags))
      (error 'parse "does not read" text))
    (parse-header "t.sls" s)))

;; (line col) of a loc.
(define (loc->list l)
  (list (sx:loc-line l) (sx:loc-col l)))

;; An at(symbol) as (line col sym).
(define (at-symbol a)
  (append (loc->list (sx:at-loc a)) (list (sx:at-node a))))

;; An import set as a list, with the position of every node:
;; (line col library NAME), (line col only SET (line col x) ...),
;; (line col prefix SET p), (line col rename SET (line col from to) ...).
(define (set->list a)
  (let ([pos (loc->list (sx:at-loc a))]
        [s (sx:at-node a)])
    (append
     pos
     (cond
       [(sx:i_library? s) (list 'library (sx:i_library-name s))]
       [(sx:i_only? s)
        (cons* 'only (set->list (sx:i_only-set s)) (map at-symbol (sx:i_only-names s)))]
       [(sx:i_except? s)
        (cons* 'except (set->list (sx:i_except-set s))
               (map at-symbol (sx:i_except-names s)))]
       [(sx:i_prefix? s)
        (list 'prefix (set->list (sx:i_prefix-set s)) (sx:i_prefix-prefix s))]
       [(sx:i_rename? s)
        (cons* 'rename (set->list (sx:i_rename-set s))
               (map (lambda (r)
                      (let ([n (sx:at-node r)])
                        (append (loc->list (sx:at-loc r))
                                (list (sx:renaming-from n) (sx:renaming-to n)))))
                    (sx:i_rename-renames s)))]
       [else (error 'set->list "not an import set" s)]))))

(define (code->symbol c)
  (cond
    [(diag:bad_library? c) 'bad_library]
    [(diag:bad_import? c) 'bad_import]
    [(diag:bad_export? c) 'bad_export]
    [else 'other]))

;; (code line col) of a diag.
(define (diag-summary d)
  (cons (code->symbol (diag:diag-code d)) (loc->list (diag:diag-loc d))))

;; "(library (t) (export) (import " is 30 chars, so the first import
;; starts at column 31.
(define (with-imports imports)
  (string-append "(library (t) (export) (import " imports "))"))

;; The import sets of a header with these imports. Fails the test when
;; there is a diag.
(define (imports-ok name imports)
  (let-values ([(h diags) (parse (with-imports imports))])
    (check-equal! (string-append name ": no diags") '() (map diag-summary diags))
    (if h (map set->list (scope:header-imports h)) '())))

;; Checks that text gives exactly one well-formed error diag, with code
;; at line:col. Returns its message, or "" when the check failed.
(define (check-one-diag! name text code line col)
  (let-values ([(h diags) (parse text)])
    (check-equal! (string-append name ": one diag") 1 (length diags))
    (cond
      [(null? diags) ""]
      [else
       (let ([d (car diags)])
         (check! (string-append name ": ground?") (ground? d))
         (check! (string-append name ": error") (diag:error? (diag:diag-severity d)))
         (check-equal! (string-append name ": file") "t.sls"
                       (sx:loc-file (diag:diag-loc d)))
         (check-equal! (string-append name ": code and loc") (list code line col)
                       (diag-summary d))
         (diag:diag-message d))])))

;; check-one-diag! on a library with these imports. The header still
;; comes back, without the bad import.
(define (check-bad-import! name imports col)
  (let ([text (with-imports imports)])
    (check-one-diag! name text 'bad_import 1 col)
    (let-values ([(h diags) (parse text)])
      (check! (string-append name ": header") (and h #t)))))

;; The message of the only diag of a library with these imports, with
;; code and loc checked.
(define (bad-import-message name imports col)
  (check-one-diag! name (with-imports imports) 'bad_import 1 col))

;; The import sets that checked-imports keeps, for a header with these
;; imports. Fails the test when there is a diag.
(define (checked-ok name imports)
  (let-values ([(h diags) (parse (with-imports imports))])
    (check-equal! (string-append name ": no parse diags") '() (map diag-summary diags))
    (let-values ([(specs checked-diags) (checked-imports h)])
      (check-equal! (string-append name ": no diags") '()
                    (map diag-summary checked-diags))
      (map set->list specs))))

;; Checks that the imports parse, and that checked-imports drops the
;; only one with one bad_import diag at line 1, col. Returns its
;; message, or "" when the check failed.
(define (check-checked! name imports col)
  (let-values ([(h diags) (parse (with-imports imports))])
    (check-equal! (string-append name ": no parse diags") '() (map diag-summary diags))
    (let-values ([(specs checked-diags) (checked-imports h)])
      (check-equal! (string-append name ": dropped") '() specs)
      (check-equal! (string-append name ": one diag") (list (list 'bad_import 1 col))
                    (map diag-summary checked-diags))
      (if (null? checked-diags) "" (diag:diag-message (car checked-diags))))))

;;; A whole header

(let-values ([(h diags) (parse (string-append "(library (a b)\n  (export x\n   y)\n"
                                              "  (import (rnrs))\n"
                                              "  (define x 1)\n  (define y 2))"))])
  (check-equal! "header: no diags" '() diags)
  (check! "header: header?" (scope:header? h))
  (check! "header: header-type?" (scope:header-type? h))
  (check! "header: ground?" (ground? h))
  (check-equal! "header: file" "t.sls" (scope:header-file h))
  (check-equal! "header: name" '(1 10 (a b))
                (append (loc->list (sx:at-loc (scope:header-name h)))
                        (list (sx:at-node (scope:header-name h)))))
  (check-equal! "header: exports" '((2 11 x) (3 4 y))
                (map at-symbol (scope:header-exports h)))
  (check-equal! "header: imports" '((4 11 library (rnrs)))
                (map set->list (scope:header-imports h)))
  (check-equal! "header: body" 2 (length (scope:header-body h))))

(let-values ([(h diags) (parse "(library (a) (export) (import))")])
  (check-equal! "empty header: no diags" '() diags)
  (check-equal! "empty header: parts" '(() ())
                (list (scope:header-exports h) (scope:header-imports h))))

;;; Import sets

(check-equal! "library reference" '((1 31 library (rnrs lists)))
              (imports-ok "reference" "(rnrs lists)"))

(check-equal! "only"
              '((1 31 only (1 37 library (rnrs)) (1 44 car) (1 48 cdr)))
              (imports-ok "only" "(only (rnrs) car cdr)"))

(check-equal! "only, no names" '((1 31 only (1 37 library (rnrs))))
              (imports-ok "only, no names" "(only (rnrs))"))

(check-equal! "only: a repeated name is kept once"
              '((1 31 only (1 37 library (rnrs)) (1 44 car)))
              (imports-ok "only twice" "(only (rnrs) car car)"))

(check-equal! "except"
              '((1 31 except (1 39 library (rnrs)) (1 46 car)))
              (imports-ok "except" "(except (rnrs) car)"))

(check-equal! "prefix" '((1 31 prefix (1 39 library (rnrs)) r:))
              (imports-ok "prefix" "(prefix (rnrs) r:)"))

(check-equal! "rename"
              '((1 31 rename (1 39 library (rnrs)) (1 46 car kar) (1 56 cdr kdr)))
              (imports-ok "rename" "(rename (rnrs) (car kar) (cdr kdr))"))

(check-equal! "nested sets"
              '((1 31 prefix
                   (1 39 rename
                      (1 47 only (1 53 library (rnrs)) (1 60 car))
                      (1 65 car kar))
                   p:))
              (imports-ok "nested" "(prefix (rename (only (rnrs) car) (car kar)) p:)"))

(check-equal! "several specs, on several lines"
              '((1 31 library (rnrs))
                (2 2 library (vhc std))
                (3 2 only (3 8 library (vhc match)) (3 20 match)))
              (imports-ok "several" "(rnrs)\n (vhc std)\n (only (vhc match) match)"))

;; for is dropped: the set takes its place, with the loc of the for.
(check-equal! "for"
              '((1 31 library (rnrs))
                (1 55 only (1 66 library (vhc std)) (1 76 pair)))
              (imports-ok "for"
                          (string-append "(for (rnrs) run expand)"
                                         " (for (only (vhc std) pair)"
                                         " (meta 0) (meta -1))")))

(check-equal! "for, no levels" '((1 31 library (rnrs)))
              (imports-ok "for, no levels" "(for (rnrs))"))

;;; Allowed (ychr ...) libraries

(check-equal! "ground-types under prefix"
              '((1 31 prefix (1 39 library (ychr ground-types sx)) sx:))
              (checked-ok "ground" "(prefix (ychr ground-types sx) sx:)"))

(check-equal! "ground-types under for and prefix"
              '((1 31 prefix (1 44 library (ychr ground-types sx)) sx:))
              (checked-ok "ground for" "(for (prefix (ychr ground-types sx) sx:) run)"))

(check-equal! "runtime and generated, under any set"
              '((1 31 only (1 37 library (ychr runtime)) (1 52 ground?))
                (1 61 rename (1 69 library (ychr generated checker)) (1 94 a b)))
              (checked-ok "trusted"
                          (string-append "(only (ychr runtime) ground?)"
                                         " (rename (ychr generated checker) (a b))")))

(check-equal! "prefix on runtime, bare generated"
              '((1 31 prefix (1 39 library (ychr runtime)) r:)
                (1 58 library (ychr generated checker)))
              (checked-ok "trusted 2"
                          "(prefix (ychr runtime) r:) (ychr generated checker)"))

(check-equal! "other libraries pass" '((1 31 library (rnrs)) (1 38 library (a b)))
              (checked-ok "others" "(rnrs) (a b)"))

;;; Bad library forms

(define not-a-library
  "expected (library NAME (export NAME ...) (import IMPORT ...) BODY ...)")

(check-equal! "not a list: message" not-a-library
              (check-one-diag! "not a list" "lib" 'bad_library 1 1))
(check-one-diag! "dotted" "(library (t) (export) (import) . x)" 'bad_library 1 1)
(check-one-diag! "wrong head" "(module (t) (export) (import))" 'bad_library 1 1)
(check-one-diag! "missing import" "(library (t) (export))" 'bad_library 1 1)
(check-equal! "export clause: message" "expected (export NAME ...)"
              (check-one-diag! "export clause" "(library (t) (exports) (import))"
                               'bad_library 1 14))
(check-equal! "import clause: message" "expected (import IMPORT ...)"
              (check-one-diag! "import clause" "(library (t) (export) [x])"
                               'bad_library 1 23))
(check-equal! "empty name: message" "a library name is a list of symbols"
              (check-one-diag! "empty name" "(library () (export) (import))"
                               'bad_library 1 10))
(check-one-diag! "name not a list" "(library t (export) (import))" 'bad_library 1 10)
(check-one-diag! "name with a string" "(library (t \"u\") (export) (import))"
                 'bad_library 1 10)
(check-equal! "versioned name: message" "library versions are not supported"
              (check-one-diag! "versioned name" "(library (t (1 0)) (export) (import))"
                               'bad_library 1 13))
(check-one-diag! "empty version" "(library (t ()) (export) (import))" 'bad_library 1 13)

(let-values ([(h diags) (parse "(library (t (1)) (export) (import))")])
  (check-equal! "bad name: no header" #f h))

;; The diags of a bad name, export and import all come out, in order.
(let-values ([(h diags) (parse (string-append "(library (t (1))\n"
                                              " (export (rename (a b)))\n"
                                              " (import (rnrs (6))))"))])
  (check-equal! "several diags"
                '((bad_library 1 13) (bad_export 2 10) (bad_import 3 16))
                (map diag-summary diags)))

;;; Bad exports

(check-equal! "rename in export: message" "rename in export is not supported in M0"
              (check-one-diag! "rename in export"
                               "(library (t) (export x (rename (a b))) (import))"
                               'bad_export 1 24))
(check-equal! "non-symbol export: message" "an export must be a name"
              (check-one-diag! "non-symbol export" "(library (t) (export 1) (import))"
                               'bad_export 1 22))

(let ([text "(library (t) (export x y\n x) (import))"])
  (check-equal! "export twice: message" "x is exported twice"
                (check-one-diag! "export twice" text 'bad_export 2 2))
  (let-values ([(h diags) (parse text)])
    (check-equal! "export twice: note" '((1 22) "first exported here")
                  (let ([n (car (diag:diag-details (car diags)))])
                    (list (loc->list (diag:note-loc n)) (diag:note-message n))))
    (check-equal! "export twice: kept once" '((1 22 x) (1 24 y))
                  (map at-symbol (scope:header-exports h)))))

;;; Bad imports

(check-bad-import! "bare symbol" "rnrs" 31)
(check-bad-import! "empty reference" "()" 31)
(check-bad-import! "number in reference" "(rnrs 1 lists)" 31)
(check-equal! "versioned import: message" "library versions are not supported"
              (bad-import-message "versioned import" "(rnrs (6))" 37))
(check-bad-import! "version with a clause" "(rnrs (>= 6))" 37)
(check-equal! "(library ...): message" "(library ...) in an import is not supported"
              (bad-import-message "(library ...)" "(library (rnrs))" 31))
(check-equal! "Chez-only form: message" "add-prefix is a Chez-only import form"
              (bad-import-message "add-prefix" "(add-prefix (rnrs) r:)" 31))
(check-bad-import! "drop-prefix" "(drop-prefix (rnrs) r:)" 31)
(check-bad-import! "alias" "(alias (rnrs) car kar)" 31)
(check-bad-import! "only with no set" "(only)" 31)
(check-bad-import! "only with a bad name" "(only (rnrs) car 1)" 48)
(check-bad-import! "except with no set" "(except)" 31)
(check-bad-import! "bad set under only" "(only (rnrs (6)) car)" 43)
(check-bad-import! "prefix with no prefix" "(prefix (rnrs))" 31)
(check-bad-import! "prefix with two" "(prefix (rnrs) a b)" 31)
(check-bad-import! "prefix not a symbol" "(prefix (rnrs) \"r\")" 46)
(check-bad-import! "rename with no set" "(rename)" 31)
(check-bad-import! "rename pair of three" "(rename (rnrs) (a b c))" 46)
(check-bad-import! "rename not a pair" "(rename (rnrs) a)" 46)
(check-equal! "rename twice: message" "car is renamed twice"
              (bad-import-message "rename twice" "(rename (rnrs) (car a) (car b))" 54))
(check-equal! "nested for: message" "for is only allowed at the top of an import"
              (bad-import-message "nested for" "(only (for (rnrs) run) car)" 37))
(check-bad-import! "for with no set" "(for)" 31)
(check-equal! "bad level: message" "an import level is run, expand or (meta N)"
              (bad-import-message "bad level" "(for (rnrs) later)" 43))
(check-bad-import! "meta not an integer" "(for (rnrs) (meta x))" 43)
(check-bad-import! "meta 1.5" "(for (rnrs) (meta 1.5))" 43)
(check-equal! "improper only: message" "expected (only IMPORT-SET NAME ...)"
              (bad-import-message "improper only" "(only (rnrs) car . cdr)" 31))
(check-equal! "improper reference: message" "a library name is a list of symbols"
              (bad-import-message "improper reference" "(rnrs . lists)" 31))
(check-equal! "only a version: message" "a library name is a list of symbols"
              (bad-import-message "only a version" "((6))" 31))

;; One bad import spec doesn't stop the others.
(let-values ([(h diags) (parse (with-imports "(rnrs (6)) (vhc std) (only)"))])
  (check-equal! "bad imports: diags" '((bad_import 1 37) (bad_import 1 52))
                (map diag-summary diags))
  (check-equal! "bad imports: the good one is kept" '((1 42 library (vhc std)))
                (map set->list (scope:header-imports h))))

;;; D131 and the (ychr ...) libraries
;;; These parse: checked-imports rejects them.

(define d131-message
  (string-append "(ychr ground-types sx) must be imported as"
                 " (prefix (ychr ground-types sx) p:): match needs p:C? next to p:C"))

(check-equal! "bare ground-types: message" d131-message
              (check-checked! "bare ground-types" "(ychr ground-types sx)" 31))
(check-checked! "only on ground-types" "(only (ychr ground-types sx) loc)" 37)
(check-checked! "except on ground-types" "(except (ychr ground-types sx) loc)" 39)
(check-checked! "rename on ground-types" "(rename (ychr ground-types sx) (loc l))" 39)
(check-checked! "prefix over rename on ground-types"
                "(prefix (rename (ychr ground-types sx) (loc l)) sx:)" 47)
(check-checked! "double prefix on ground-types"
                "(prefix (prefix (ychr ground-types sx) a:) b:)" 47)
(check-checked! "only over prefix on ground-types"
                "(only (prefix (ychr ground-types sx) s:) s:loc)" 45)
(check-checked! "except over prefix on ground-types"
                "(except (prefix (ychr ground-types sx) s:) s:loc)" 47)
(check-checked! "only over prefix on ground-types, under for"
                "(for (only (prefix (ychr ground-types sx) s:) s:loc) run)" 50)
;; The set under for takes the loc of the for.
(check-checked! "bare ground-types under for" "(for (ychr ground-types sx) run)" 31)
(check-equal! "ychr types: message"
              "(ychr types sx) is not built in M0: use (ychr ground-types sx)"
              (check-checked! "ychr types" "(prefix (ychr types sx) sx:)" 39))
(check-equal! "ychr var: message" "(ychr var) is not available to checked code"
              (check-checked! "ychr var" "(only (ychr var) term-arg)" 37))
(check-checked! "ychr" "(ychr)" 31)
(check-checked! "scheme" "(scheme)" 31)
(check-checked! "ychr ground-types, no module" "(prefix (ychr ground-types) p:)" 39)
(check-checked! "ychr ground-types, extra part"
                "(prefix (ychr ground-types sx extra) p:)" 39)
(check-checked! "ychr generated, no module" "(ychr generated)" 31)

;; Only the bad specs are dropped, each with its diag.
(let-values ([(h diags)
              (parse (with-imports "(ychr var) (rnrs) (ychr ground-types sx)"))])
  (let-values ([(specs checked-diags) (checked-imports h)])
    (check-equal! "checked: kept" '((1 42 library (rnrs))) (map set->list specs))
    (check-equal! "checked: diags" '((bad_import 1 31) (bad_import 1 49))
                  (map diag-summary checked-diags))))

;;; Our own libraries

;; The .sls files right under dir, or () when there is no dir.
(define (sls-files dir)
  (if (file-directory? dir)
      (map (lambda (f) (string-append dir "/" f))
           (filter (lambda (f)
                     (let ([n (string-length f)])
                       (and (> n 4) (string=? (substring f (- n 4) n) ".sls"))))
                   (directory-list dir)))
      '()))

;; The header of the library at path, and the read and header diags
;; as (code line col).
(define (parse-file path)
  (let-values ([(s read-diags) (read-library path (read-file->string path))])
    (let-values ([(h diags) (if s (parse-header path s) (values #f '()))])
      (values h (map diag-summary (append read-diags diags))))))

;; Trusted ones too: vhc/match.sls imports (ychr var), and that is fine
;; for parse-header.
(for-each
 (lambda (path)
   (let-values ([(h diags) (parse-file path)])
     (check-equal! (string-append path ": header parses") '(#t ())
                   (list (and h #t) diags))))
 (append (sls-files "checker") (sls-files "vhc")
         (sls-files "tests/checker/pass") (sls-files "tests/sample")))
