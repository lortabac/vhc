;;; The primop libraries against the primop table (docs/runtime.md):
;;; each export is a table primop by Note [Primop names] in (vhc
;;; backend names), with the table's arity and result count. Not an
;;; rt- test: it needs the backend, which the portable pass can't
;;; load.
(import (chezscheme) (tests harness)
        (vhc std)
        (vhc match)
        (vhc backend names)
        (vhc backend primops)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types primops) p:))

;; The libraries under test. A new primop library goes here.
(define libraries
  '((vhc runtime primops-int) (vhc runtime primops-narrow) (vhc runtime primops-float)))

(define env (apply environment libraries))

(define exports
  (apply append (map (lambda (lib) (environment-symbols (environment lib))) libraries)))

(define (sort-strings xs) (list-sort string<? xs))

;;; Each export is a primop

(check-equal! "every export decodes to a table primop" '()
              (filter (lambda (s)
                        (let ([occ (decode-primop s)])
                          (not (and occ (lookup-primop occ)))))
                      exports))

;; The table entry of export sym.
(define (entry sym)
  (let* ([occ (decode-primop sym)]
         [op (and occ (lookup-primop occ))])
    (or op (error 'entry "not a primop" sym))))

;; A sample argument of the rep of prep p: 1 for the integer reps,
;; 1.0 for Double# and Float#. A new rep needs a case here.
(define (sample-arg p)
  (match p
    [(p:mono r)
     (cond
       [(or (core:int? r) (core:int8? r) (core:int16? r) (core:int32? r)
            (core:int64? r) (core:word? r) (core:word8? r) (core:word16? r)
            (core:word32? r) (core:word64? r))
        1]
       [(or (core:double? r) (core:float? r)) 1.0]
       [else (error 'sample-arg "no sample for rep" r)])]
    [else (error 'sample-arg "not a mono rep" p)]))

;; The number of values of a primop's result: a tuple's size, else 1.
(define (result-count op)
  (match (p:primop-res op)
    [(p:mono r) (if (core:tuple? r) (length (core:tuple-reps r)) 1)]
    [else 1]))

(for-each
 (lambda (sym)
   (when (decode-primop sym)
     (let* ([op (entry sym)]
            [f (eval sym env)]
            [args (map sample-arg (p:primop-args op))])
       (check-equal! (format "~a: arity" sym) (expt 2 (p:primop-arity op))
                     (procedure-arity-mask f))
       (check-equal! (format "~a: result count" sym) (result-count op)
                     (length (call-with-values (lambda () (apply f args)) list))))))
 exports)

;;; The exports

(define int-occs
  '("+#" "-#" "*#" "quotInt#" "remInt#" "quotRemInt#" "andI#" "orI#" "xorI#" "notI#"
    "negateInt#" ">#" ">=#" "==#" "/=#" "<#" "<=#" "chr#" "int2Word#"
    "uncheckedIShiftL#" "uncheckedIShiftRA#" "uncheckedIShiftRL#"))

(define word-occs
  '("plusWord#" "minusWord#" "timesWord#" "quotWord#" "remWord#" "quotRemWord#"
    "and#" "or#" "xor#" "not#" "uncheckedShiftL#" "uncheckedShiftRL#" "word2Int#"
    "gtWord#" "geWord#" "eqWord#" "neWord#" "ltWord#" "leWord#"))

(define char-occs
  '("ord#" "gtChar#" "geChar#" "eqChar#" "neChar#" "ltChar#" "leChar#"))

(define narrow-occs
  '("narrow8Int#" "narrow16Int#" "narrow32Int#"
    "narrow8Word#" "narrow16Word#" "narrow32Word#"))

(define int64-occs
  '("int64ToInt#" "intToInt64#" "negateInt64#" "plusInt64#" "subInt64#" "timesInt64#"
    "quotInt64#" "remInt64#" "uncheckedIShiftL64#" "uncheckedIShiftRA64#"
    "uncheckedIShiftRL64#" "int64ToWord64#" "eqInt64#" "geInt64#" "gtInt64#"
    "leInt64#" "ltInt64#" "neInt64#"))

(define word64-occs
  '("word64ToWord#" "wordToWord64#" "plusWord64#" "subWord64#" "timesWord64#"
    "quotWord64#" "remWord64#" "and64#" "or64#" "xor64#" "not64#"
    "uncheckedShiftL64#" "uncheckedShiftRL64#" "word64ToInt64#" "eqWord64#"
    "geWord64#" "gtWord64#" "leWord64#" "ltWord64#" "neWord64#"))

;; The IntN# and WordN# occs of width n (8, 16 or 32).
(define (intn-occs n)
  (map (lambda (f) (format f n))
       '("int~aToInt#" "intToInt~a#" "negateInt~a#" "plusInt~a#" "subInt~a#"
         "timesInt~a#" "quotInt~a#" "remInt~a#" "quotRemInt~a#"
         "uncheckedShiftLInt~a#" "uncheckedShiftRAInt~a#" "uncheckedShiftRLInt~a#"
         "eqInt~a#" "geInt~a#" "gtInt~a#" "leInt~a#" "ltInt~a#" "neInt~a#")))

(define (wordn-occs n)
  (map (lambda (f) (format f n))
       '("word~aToWord#" "wordToWord~a#" "plusWord~a#" "subWord~a#" "timesWord~a#"
         "quotWord~a#" "remWord~a#" "quotRemWord~a#" "andWord~a#" "orWord~a#"
         "xorWord~a#" "notWord~a#" "uncheckedShiftLWord~a#" "uncheckedShiftRLWord~a#"
         "eqWord~a#" "geWord~a#" "gtWord~a#" "leWord~a#" "ltWord~a#" "neWord~a#")))

;; The two conversions between IntN# and WordN#.
(define (int-word-occs n)
  (list (format "int~aToWord~a#" n n) (format "word~aToInt~a#" n n)))

(define sized-occs
  (apply append
         (map (lambda (n) (append (intn-occs n) (wordn-occs n) (int-word-occs n)))
              '(8 16 32))))

(check-equal! "120 IntN# and WordN# primops" 120 (length sized-occs))

(define double-occs
  '("==##" "/=##" "<##" "<=##" ">##" ">=##" "+##" "-##" "*##" "/##"
    "negateDouble#" "fabsDouble#" "sqrtDouble#" "double2Int#" "double2Float#"))

(define float-occs
  '("eqFloat#" "neFloat#" "ltFloat#" "leFloat#" "gtFloat#" "geFloat#"
    "plusFloat#" "minusFloat#" "timesFloat#" "divideFloat#" "negateFloat#"
    "fabsFloat#" "sqrtFloat#" "float2Int#" "float2Double#"))

(define conversion-occs '("int2Double#" "int2Float#" "word2Double#" "word2Float#"))

(check-equal! "34 float primops" 34
              (length (append double-occs float-occs conversion-occs)))

(define expected
  (append int-occs word-occs char-occs narrow-occs int64-occs word64-occs
          sized-occs double-occs float-occs conversion-occs))

(check-equal! "246 expected primops" 246 (length expected))

(check-equal! "exports are the expected primops" (sort-strings expected)
              (sort-strings
               (map (lambda (s) (or (decode-primop s) "?")) exports)))

;; The integer and char primops that test programs use first.
(define first-names
  '("+#" "-#" "<#" "<=#" "==#" "/=#" ">#" ">=#" "quotInt#" "remInt#" "quotRemInt#"
    "andI#" "orI#" "notI#" "uncheckedIShiftL#" "eqWord#" "neWord#" "ltWord#"
    "leWord#" "gtWord#" "geWord#" "and#" "or#" "xor#" "int2Word#" "word2Int#"
    "chr#" "ord#" "eqChar#" "neChar#" "ltChar#" "leChar#" "gtChar#" "geChar#"))

(check-equal! "the first names are exported" '()
              (filter (lambda (o) (not (memp (lambda (e) (string=? e o)) expected)))
                      first-names))

;;; The name rule of rt-primops-oracle.ss is primop-symbol

;; The oracle test's copy of the rule.
(define (occ->symbol occ)
  (string->symbol
   (string-append "prim:"
                  (list->string
                   (map (lambda (c) (if (char=? c #\#) #\^ c)) (string->list occ))))))

(check-equal! "the oracle's rule is primop-symbol" '()
              (filter (lambda (op)
                        (not (eq? (occ->symbol (p:primop-occ op))
                                  (primop-symbol (p:primop-occ op)))))
                      all-primops))
