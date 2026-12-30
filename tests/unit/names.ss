;;; (vhc backend names): mangled names and the object layout (spec
;;; §9.1, D195). See Note [Mangled names] in (vhc backend names).
(import (chezscheme)
        (tests harness)
        (vhc std)
        (vhc backend names)
        (vhc core read)
        (vhc backend primops)
        (only (vhc runtime exception) runtime-roots)
        (only (vhc backend roots) program-roots)
        (prefix (ychr ground-types primops) p:)
        (only (tests core-util) term->datum vcore-files golden-dir)
        (prefix (ychr ground-types core) core:))

(define (e u m o) (core:make-e u m o))
(define (l o n) (core:make-l o n))

;; A name as a list, to compare.
(define (name->list x)
  (if (core:e? x)
      (list 'e (core:e-unit x) (core:e-module x) (core:e-occ x))
      (list 'l (core:l-occ x) (core:l-serial x))))

(define (opt-name->list x)
  (if x (name->list x) 'none))

(define (opt-thunk->list x)
  (if x (list (name->list (fst x)) (snd x)) 'none))

(define (opt-string->list x)
  (if x (list (core:e-unit (fst x)) (core:e-module (fst x)) (snd x)) 'none))

;;; Exact spellings

(define base "GHC.Internal.Base")
(define types "GHC.Internal.Types")

(define (top-text u m o) (symbol->string (top-symbol (e u m o))))

(check-equal! "map" "ghc-internal:GHC.Internal.Base.map"
              (top-text "ghc-internal" base "map"))
(check-equal! "cons" "ghc-internal:GHC.Internal.Types.:"
              (top-text "ghc-internal" types ":"))
(check-equal! "nil" "ghc-internal:GHC.Internal.Types.[]"
              (top-text "ghc-internal" types "[]"))
(check-equal! "dfun" "main:M.$fEq" (top-text "main" "M" "$fEq"))
(check-equal! "class con" "main:M.C:Eq" (top-text "main" "M" "C:Eq"))
(check-equal! "field" "main:M.$fld:T:x" (top-text "main" "M" "$fld:T:x"))
(check-equal! "dot occ" "ghc-internal:GHC.Internal.Base.%."
              (top-text "ghc-internal" base "."))
(check-equal! "percent occ" "ghc-internal:GHC.Internal.Real.%%"
              (top-text "ghc-internal" "GHC.Internal.Real" "%"))
(check-equal! ":Main" "main::Main.main" (top-text "main" ":Main" "main"))
;; GHC's root main is in unit main, whatever the module's unit.
(check! "root-main?" (root-main? (e "main" ":Main" "main")))
(check! "root-main?: another unit"
        (not (root-main? (e "hello-0.1-inplace" ":Main" "main"))))
(check-equal! "root-main-name" '(e "main" ":Main" "main") (name->list root-main-name))
(check! "root-main?: another occ" (not (root-main? (e "main" ":Main" "main2"))))
(check! "root-main?: Main.main" (not (root-main? (e "main" "Main" "main"))))
(check! "root-main?: an l name" (not (root-main? (l "main" 0))))
(check-equal! "unit escapes" "a%:b%%:M.x" (top-text "a:b%" "M" "x"))
(check-equal! "module escapes %" "u:A%%B.x" (top-text "u" "A%B" "x"))
(check-equal! "rtd" "u:M.Just%rtd" (symbol->string (rtd-symbol (e "u" "M" "Just"))))
(check-equal! "thunk code 0" "u:M.f%t0"
              (symbol->string (thunk-code-symbol (e "u" "M" "f") 0)))
(check-equal! "thunk code 12" "u:M.f%t12"
              (symbol->string (thunk-code-symbol (e "u" "M" "f") 12)))
(check-equal! "string 0" "u:M.%s0" (symbol->string (string-symbol "u" "M" 0)))
(check-equal! "string 7, escapes" "a%:b:A%%B.%s7"
              (symbol->string (string-symbol "a:b" "A%B" 7)))
(check-error! "string -1" (lambda () (string-symbol "u" "M" -1)))
(check-equal! "foreign 0" "u:M.%f0" (symbol->string (foreign-symbol "u" "M" 0)))
(check-equal! "foreign 12, escapes" "a%:b:A%%B.%f12"
              (symbol->string (foreign-symbol "a:b" "A%B" 12)))
(check-error! "foreign -1" (lambda () (foreign-symbol "u" "M" -1)))
(check-equal! "dynamic 0" "u:M.%d0" (symbol->string (dynamic-symbol "u" "M" 0)))
(check-equal! "dynamic 4, escapes" "a%:b:A%%B.%d4"
              (symbol->string (dynamic-symbol "a:b" "A%B" 4)))
(check-error! "dynamic -1" (lambda () (dynamic-symbol "u" "M" -1)))
(check-equal! "label 0" "u:M.%l0" (symbol->string (label-symbol "u" "M" 0)))
(check-equal! "label 5, escapes" "a%:b:A%%B.%l5"
              (symbol->string (label-symbol "a:b" "A%B" 5)))
(check-error! "label -1" (lambda () (label-symbol "u" "M" -1)))
(check-equal! "local" "x%3" (symbol->string (local-symbol (l "x" 3))))
(check-equal! "local escapes" "a%.b%:c%%%1"
              (symbol->string (local-symbol (l "a.b:c%" 1))))
(check-error! "top-symbol of l" (lambda () (top-symbol (l "x" 1))))
(check-error! "rtd-symbol of l" (lambda () (rtd-symbol (l "x" 1))))
(check-error! "local-symbol of e" (lambda () (local-symbol (e "u" "M" "x"))))
(check-error! "thunk code -1" (lambda () (thunk-code-symbol (e "u" "M" "f") -1)))
(check-error! "thunk code 1.5" (lambda () (thunk-code-symbol (e "u" "M" "f") 1.5)))
(check-error! "local serial -1" (lambda () (local-symbol (l "x" -1))))

;;; Round trip and disjointness

(define units '("base" "ghc-internal" "main" "base-4.22.0.0-2cc2" "" "a:b" "a%b" "a.b"
                "%" "a%"))
(define modules '("GHC.Internal.Base" ":Main" "A" "A." ".A" "%" "" "A:B" "A%.B" "%:"))
(define occs '("" "." ".." "%" "%%" "%t0" "%rtd" "a%t1" ":" "::" "[]" "(#,#)" "$fEq"
               "C:Eq" "$fld:T:x" "|" "a|b" "B.c" "λ" "x y" "\\" "\"" "1" "%." "%:"))

;; (kind expected symbol): kind is top, rtd, thunk, string, foreign,
;; dynamic, label or local.
(define (case-of kind expected sym) (list kind expected sym))

;; The top, rtd and thunk code cases of e name n.
(define (e-cases n)
  (cons* (case-of 'top (name->list n) (top-symbol n))
         (case-of 'rtd (name->list n) (rtd-symbol n))
         (map (lambda (k)
                (case-of 'thunk (list (name->list n) k) (thunk-code-symbol n k)))
              '(0 1 10))))

;; The local cases of occ o.
(define (l-cases o)
  (map (lambda (k)
         (let ([n (l o k)])
           (case-of 'local (name->list n) (local-symbol n))))
       '(0 7)))

(define e-names
  (apply append
         (map (lambda (u)
                (apply append
                       (map (lambda (m) (map (lambda (o) (e u m o)) occs))
                            modules)))
              units)))

;; The cases of kind for each unit, module and k, the symbol from
;; (encode u m k).
(define (module-entry-cases kind encode)
  (apply append
         (map (lambda (u)
                (apply append
                       (map (lambda (m)
                              (map (lambda (k) (case-of kind (list u m k) (encode u m k)))
                                   '(0 3 10)))
                            modules)))
              units)))

(define cases
  (append (apply append (map e-cases e-names))
          (module-entry-cases 'string string-symbol)
          (module-entry-cases 'foreign foreign-symbol)
          (module-entry-cases 'dynamic dynamic-symbol)
          (module-entry-cases 'label label-symbol)
          (apply append (map l-cases occs))))

;; What each decoder gives on sym, as lists.
(define (decodes sym)
  (list (pair 'top (opt-name->list (decode-top sym)))
        (pair 'rtd (opt-name->list (decode-rtd sym)))
        (pair 'thunk (opt-thunk->list (decode-thunk-code sym)))
        (pair 'string (opt-string->list (decode-string sym)))
        (pair 'foreign (opt-string->list (decode-foreign sym)))
        (pair 'dynamic (opt-string->list (decode-dynamic sym)))
        (pair 'label (opt-string->list (decode-label sym)))
        (pair 'local (opt-name->list (decode-local sym)))))

(define bad-cases
  (filter
   (lambda (c)
     (let ([kind (car c)] [expected (cadr c)] [sym (caddr c)])
       (not (equal? (decodes sym)
                    (map (lambda (k) (pair k (if (eq? k kind) expected 'none)))
                         '(top rtd thunk string foreign dynamic label local))))))
   cases))

(check-equal! "round trip, other decoders none" '() (map caddr bad-cases))

(let ([h (make-eq-hashtable)])
  (for-each (lambda (c) (hashtable-set! h (caddr c) #t)) cases)
  (check-equal! "all symbols differ" (length cases) (hashtable-size h)))

;; Symbols no encoder writes.
(define (decodes-to-nothing? sym)
  (for-all (lambda (p) (eq? (snd p) 'none)) (decodes sym)))

(check-equal! "not canonical" '()
              (filter (lambda (s) (not (decodes-to-nothing? s)))
                      (map string->symbol
                           '("u:M.f%t01" "u:M.f%t" "u:M.f%t-1" "u:M.a%" "u:M.a%x"
                             "u:M.f%rtd%%" "u:M.f%rtdx" "x%" "x%03" "x%3a" "x.y%1" "x:y%1"
                             "u%.:M.x" "u:A%.b.c" "u:M" "u" "map" "x" "a.b" "%v1" ""
                             "u:M.%s" "u:M.%s01" "u:M.%sx" "u:M.x%s0" "u:M.%s0%%"
                             "u:M.%f" "u:M.%f01" "u:M.%fx" "u:M.x%f0" "u:M.%f0%%"
                             "u:M.%d" "u:M.%d01" "u:M.%dx" "u:M.x%d0" "u:M.%d0%%"
                             "u:M.%l" "u:M.%l01" "u:M.%lx" "u:M.x%l0" "u:M.%l0%%"))))

;; Every symbol of up to 4 chars over a small alphabet: a decoder that
;; accepts it re-encodes it to the same symbol, and at most one does.
(define alphabet '(#\% #\. #\: #\t #\r #\s #\f #\d #\l #\0 #\a))

;; The strings of n chars over alphabet.
(define (strings-of n)
  (if (= n 0)
      '("")
      (apply append
             (map (lambda (s) (map (lambda (c) (string-append s (string c))) alphabet))
                  (strings-of (- n 1))))))

;; The symbols the decoders of sym re-encode to, one per decoder that
;; accepts it.
(define (re-encodings sym)
  (let ([top (decode-top sym)]
        [rtd (decode-rtd sym)]
        [thunk (decode-thunk-code sym)]
        [str (decode-string sym)]
        [foreign (decode-foreign sym)]
        [dynamic (decode-dynamic sym)]
        [label (decode-label sym)]
        [local (decode-local sym)])
    (append (if top (list (top-symbol top)) '())
            (if rtd (list (rtd-symbol rtd)) '())
            (if thunk (list (thunk-code-symbol (fst thunk) (snd thunk))) '())
            (if str
                (list (string-symbol (core:e-unit (fst str)) (core:e-module (fst str))
                                     (snd str)))
                '())
            (if foreign
                (list (foreign-symbol (core:e-unit (fst foreign))
                                      (core:e-module (fst foreign))
                                      (snd foreign)))
                '())
            (if dynamic
                (list (dynamic-symbol (core:e-unit (fst dynamic))
                                      (core:e-module (fst dynamic))
                                      (snd dynamic)))
                '())
            (if label
                (list (label-symbol (core:e-unit (fst label)) (core:e-module (fst label))
                                    (snd label)))
                '())
            (if local (list (local-symbol local)) '()))))

(define short-symbols
  (map string->symbol (apply append (map strings-of '(0 1 2 3 4)))))

(check-equal! "short strings: count" 16105 (length short-symbols))
(check! "short strings: some decode"
        (> (length (filter (lambda (s) (pair? (re-encodings s))) short-symbols)) 100))
(check-equal! "short strings: canonical and one form" '()
              (filter (lambda (s)
                        (let ([r (re-encodings s)])
                          (not (or (null? r)
                                   (and (null? (cdr r)) (eq? (car r) s))))))
                      short-symbols))

;;; Names in the in-repo Core

;; Every (e U M O) and (l O N) in a datum.
(define (datum-names d acc)
  (cond
    [(and (pair? d) (eq? (car d) 'e) (= (length d) 4)
          (for-all string? (cdr d)))
     (cons (core:make-e (cadr d) (caddr d) (cadddr d)) acc)]
    [(and (pair? d) (eq? (car d) 'l) (= (length d) 3)
          (string? (cadr d)) (fixnum? (caddr d)))
     (cons (core:make-l (cadr d) (caddr d)) acc)]
    [(list? d) (fold-left (lambda (acc x) (datum-names x acc)) acc d)]
    [else acc]))

(define core-dirs (list golden-dir "tests/core/sexp/pass"))

(define core-paths
  (apply append
         (map (lambda (dir)
                (map (lambda (rel) (string-append dir "/" rel)) (vcore-files dir)))
              core-dirs)))

;; Each path with its Core, or #f when it didn't read.
(define core-files
  (map (lambda (path)
         (let-values ([(v diags) (read-core-file path)])
           (pair path v)))
       core-paths))

(check! "in-repo Core: 40 files or more" (>= (length core-files) 40))
(check-equal! "in-repo Core reads" '()
              (map fst (filter (lambda (f) (not (snd f))) core-files)))

(define core-names
  (apply append
         (map (lambda (f) (if (snd f) (datum-names (term->datum (snd f)) '()) '()))
              core-files)))

(check! "in-repo Core has e names" (exists core:e? core-names))
(check! "in-repo Core has l names" (exists core:l? core-names))

(check-equal! "in-repo Core names round trip" '()
              (map name->list
                   (filter
                    (lambda (n)
                      (if (core:e? n)
                          (not (and (equal? (opt-name->list (decode-top (top-symbol n)))
                                            (name->list n))
                                    (equal? (opt-name->list (decode-rtd (rtd-symbol n)))
                                            (name->list n))
                                    (equal? (opt-thunk->list
                                             (decode-thunk-code (thunk-code-symbol n 3)))
                                            (list (name->list n) 3))))
                          (not (equal? (opt-name->list (decode-local (local-symbol n)))
                                       (name->list n)))))
                    core-names)))

;;; Chez names

(check-equal! "no Chez name has %" '()
              (filter (lambda (s) (memv #\% (string->list (symbol->string s))))
                      (environment-symbols (scheme-environment))))

(check-equal! "no Chez name decodes" '()
              (filter (lambda (s) (not (decodes-to-nothing? s)))
                      (environment-symbols (scheme-environment))))

;;; Primops (Note [Primop names])

(define (primop-text occ) (symbol->string (primop-symbol occ)))

(check-equal! "primop +#" "prim:+^" (primop-text "+#"))
(check-equal! "primop /=##" "prim:/=^^" (primop-text "/=##"))
(check-equal! "primop quotRemInt8#" "prim:quotRemInt8^" (primop-text "quotRemInt8#"))
(check-equal! "decode prim:+^" "+#" (decode-primop 'prim:+^))
(check-equal! "decode prim:<=^" "<=#" (decode-primop 'prim:<=^))
(for-each
 (lambda (bad)
   (check-error! (format "primop-symbol ~s" bad) (lambda () (primop-symbol bad))))
 '("" "a^" "a.b" "a%" "a:b" "λ#" "a b"))
(check-equal! "not primop symbols" '()
              (filter decode-primop
                      (map string->symbol
                           '("prim:" "prim" "prim:a#" "prim:a.b" "prim:a%" "prim:a:b"
                             "Prim:a" "u:M.x" "x%1" "+"))))

;; Chez writes them without bars, and they read back.
(check-equal! "primop symbols write plainly" "prim:/=^^ prim:*^ prim:-^"
              (format "~s ~s ~s" (primop-symbol "/=##") (primop-symbol "*#")
                      (primop-symbol "-#")))
(check-equal! "primop symbols read in r6rs mode" '(prim:/=^^ prim:*^)
              (let ([p (open-string-input-port "#!r6rs (prim:/=^^ prim:*^)")])
                (read p)))

(define all-occs (map p:primop-occ all-primops))

(check! "primops: 700 or more" (>= (length all-occs) 700))
(check-equal! "every occ round trips" '()
              (filter (lambda (o)
                        (let ([d (decode-primop (primop-symbol o))])
                          (not (and d (string=? d o)))))
                      all-occs))
(check-equal! "primop symbols are not mangled names" '()
              (filter (lambda (o) (not (decodes-to-nothing? (primop-symbol o))))
                      all-occs))
(check-equal! "no Chez name decodes as a primop" '()
              (filter decode-primop (environment-symbols (scheme-environment))))

;;; RTS entries (Note [RTS names])

(check-equal! "rts stg_paniczh" 'rts:stg_paniczh (rts-symbol "stg_paniczh"))
(check-equal! "rts stg_absentErrorzh" 'rts:stg_absentErrorzh
              (rts-symbol "stg_absentErrorzh"))
(for-each
 (lambda (bad)
   (check-error! (format "rts-symbol ~s" bad) (lambda () (rts-symbol bad))))
 '("" "a.b" "a%" "a:b" "a#" "a b" "λ"))
(check-equal! "rts symbols decode to nothing" '()
              (filter (lambda (s) (or (not (decodes-to-nothing? s)) (decode-primop s)))
                      (map rts-symbol '("stg_paniczh" "stg_absentErrorzh" "x_1"))))
(check-equal! "no Chez name starts with rts:" '()
              (filter (lambda (s)
                        (let ([t (symbol->string s)])
                          (and (>= (string-length t) 4)
                               (string=? (substring t 0 4) "rts:"))))
                      (environment-symbols (scheme-environment))))
(check-equal! "rts symbols write plainly" "rts:stg_paniczh"
              (format "~s" (rts-symbol "stg_paniczh")))

;;; Layout

(check-equal! "unit-dir" "out/main" (unit-dir "out" "main"))
(check-equal! "iface-path" "out/main/Decls.vbi" (iface-path "out" "main" "Decls"))
(check-equal! "object-path" "out/ghc-internal/GHC.Internal.Base.so"
              (object-path "out" "ghc-internal" "GHC.Internal.Base"))
(check-equal! ":Main path" "o/main/:Main.so" (object-path "o" "main" ":Main"))
(check-equal! "capi-path" "out/ghc-internal/GHC.Internal.Base.capi.c"
              (capi-path "out" "ghc-internal" "GHC.Internal.Base"))

(for-each
 (lambda (bad)
   (check-error! (format "unit-dir ~s" bad) (lambda () (unit-dir "out" bad)))
   (check-error! (format "iface-path unit ~s" bad)
                 (lambda () (iface-path "out" bad "M")))
   (check-error! (format "iface-path module ~s" bad)
                 (lambda () (iface-path "out" "u" bad)))
   (check-error! (format "object-path unit ~s" bad)
                 (lambda () (object-path "out" bad "M")))
   (check-error! (format "object-path module ~s" bad)
                 (lambda () (object-path "out" "u" bad)))
   (check-error! (format "capi-path unit ~s" bad)
                 (lambda () (capi-path "out" bad "M")))
   (check-error! (format "capi-path module ~s" bad)
                 (lambda () (capi-path "out" "u" bad))))
 '("" "." ".." "a/b" "/"))

;;; The runtime's own names (runtime-roots in (vhc runtime exception)):
;;; literals there, since the runtime can't import the backend. They
;;; must be what top-symbol gives for base's names.

(check-equal! "runtime-roots are base's names, mangled"
              (map (lambda (x) (top-symbol (e (car x) (cadr x) (caddr x))))
                   '(("ghc-internal" "GHC.Internal.Conc.Signal" "runHandlersPtr")
                     ("ghc-internal" "GHC.Internal.Control.Exception.Base"
                      "nestedAtomically")
                     ("ghc-internal" "GHC.Internal.Control.Exception.Base"
                      "noMatchingContinuationPrompt")
                     ("ghc-internal" "GHC.Internal.Control.Exception.Base"
                      "nonTermination")
                     ("ghc-internal" "GHC.Internal.Exception.Type"
                      "$fExceptionSomeException")
                     ("ghc-internal" "GHC.Internal.Exception.Type" "displayException")
                     ("ghc-internal" "GHC.Internal.Exception.Type" "divZeroException")
                     ("ghc-internal" "GHC.Internal.Exception.Type" "overflowException")
                     ("ghc-internal" "GHC.Internal.Exception.Type" "underflowException")
                     ("ghc-internal" "GHC.Internal.IO.Exception"
                      "allocationLimitExceeded")
                     ("ghc-internal" "GHC.Internal.IO.Exception"
                      "blockedIndefinitelyOnMVar")
                     ("ghc-internal" "GHC.Internal.IO.Exception"
                      "blockedIndefinitelyOnSTM")
                     ("ghc-internal" "GHC.Internal.IO.Exception" "stackOverflow")
                     ("ghc-internal" "GHC.Internal.TopHandler" "flushStdHandles")
                     ("ghc-internal" "GHC.Internal.TopHandler" "runIO")
                     ("ghc-internal" "GHC.Internal.TopHandler" "runNonIO")
                     ("ghc-internal" "GHC.Internal.Weak.Finalize" "runFinalizerBatch")))
              runtime-roots)

(check-equal! "runtime-roots decode to base's names"
              '((e "ghc-internal" "GHC.Internal.Conc.Signal" "runHandlersPtr")
                (e "ghc-internal" "GHC.Internal.Control.Exception.Base"
                   "nestedAtomically")
                (e "ghc-internal" "GHC.Internal.Control.Exception.Base"
                   "noMatchingContinuationPrompt")
                (e "ghc-internal" "GHC.Internal.Control.Exception.Base" "nonTermination")
                (e "ghc-internal" "GHC.Internal.Exception.Type"
                   "$fExceptionSomeException")
                (e "ghc-internal" "GHC.Internal.Exception.Type" "displayException")
                (e "ghc-internal" "GHC.Internal.Exception.Type" "divZeroException")
                (e "ghc-internal" "GHC.Internal.Exception.Type" "overflowException")
                (e "ghc-internal" "GHC.Internal.Exception.Type" "underflowException")
                (e "ghc-internal" "GHC.Internal.IO.Exception" "allocationLimitExceeded")
                (e "ghc-internal" "GHC.Internal.IO.Exception" "blockedIndefinitelyOnMVar")
                (e "ghc-internal" "GHC.Internal.IO.Exception" "blockedIndefinitelyOnSTM")
                (e "ghc-internal" "GHC.Internal.IO.Exception" "stackOverflow")
                (e "ghc-internal" "GHC.Internal.TopHandler" "flushStdHandles")
                (e "ghc-internal" "GHC.Internal.TopHandler" "runIO")
                (e "ghc-internal" "GHC.Internal.TopHandler" "runNonIO")
                (e "ghc-internal" "GHC.Internal.Weak.Finalize" "runFinalizerBatch"))
              (map (lambda (s) (opt-name->list (decode-top s))) runtime-roots))

;; program-roots ((vhc backend roots)): runMainIO, then runtime-roots.
(check-equal! "program-roots: runMainIO first, mangled"
              (top-symbol (e "ghc-internal" "GHC.Internal.TopHandler" "runMainIO"))
              (car program-roots))
(check-equal! "program-roots: then runtime-roots" runtime-roots (cdr program-roots))
(check-equal! "program-roots: 18 names" 18 (length program-roots))
(check! "program-roots: all decode"
        (for-all (lambda (s) (some? (decode-top s))) program-roots))

;;; capi names (Note [capi names])

(check-equal! "z-encode" "GHCziInternalziBase" (z-encode "GHC.Internal.Base"))
(check-equal! "z-encode z and Z" "zzZZ" (z-encode "zZ"))
(check-equal! "z-encode punctuation" "ZLZRZMZNZCzazbzczdzezgzhzizlzmznzpzqzrzszt"
              (z-encode "()[]:&|^$=>#.<-!+'\\/*"))
(check-equal! "z-encode _ and %" "zuzv" (z-encode "_%"))
(check-equal! "z-encode a space" "z20U" (z-encode " "))
(check-equal! "z-encode a letter hex" "z0e9U" (z-encode "\xe9;"))
(check-equal! "capi-c-name ghc-internal"
              "vhc_capi_ghczminternal_GHCziInternalziSystemziPosixziInternals_0"
              (capi-c-name "ghc-internal" "GHC.Internal.System.Posix.Internals" 0))
(check-equal! "capi-c-name base"
              "vhc_capi_basezm4zi22zi0zi0zm2cc2_SystemziCPUTimeziPosixziRUsage_12"
              (capi-c-name "base-4.22.0.0-2cc2" "System.CPUTime.Posix.RUsage" 12))
(check-equal! "capi-c-name :Main" "vhc_capi_main_ZCMain_0" (capi-c-name "main" ":Main" 0))
(check! "capi-c-name: _ in the parts"
        (not (string=? (capi-c-name "a_b" "c" 0) (capi-c-name "a" "b_c" 0))))
(check! "capi-c-name: z and Z"
        (not (string=? (capi-c-name "z" "M" 0) (capi-c-name "Z" "M" 0))))
(check-error! "capi-c-name: not an index" (lambda () (capi-c-name "u" "M" -1)))
(check-equal! "export-slot-name ghc-internal"
              "vhc_export_ghczminternal_GHCziInternalziConcziBound_0"
              (export-slot-name "ghc-internal" "GHC.Internal.Conc.Bound" 0))
(check-equal! "export-slot-name main" "vhc_export_main_FFI_1"
              (export-slot-name "main" "FFI" 1))
(check-error! "export-slot-name: not an index" (lambda () (export-slot-name "u" "M" -1)))
