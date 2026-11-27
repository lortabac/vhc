;;; Tests for the primop libraries (docs/runtime.md): the cases the
;;; oracle leaves out (Note [Undefined primops] in primops-int.sls),
;;; canonical results, the values of quotRem, and which procedures
;;; Chez inlines. An rt- test: it runs against both variants.
(import (chezscheme) (tests harness)
        (vhc runtime exception)
        (vhc runtime primops-int))

(define int-min (- (expt 2 63)))
(define int-max (- (expt 2 63) 1))
(define word-max (- (expt 2 64) 1))

;;; Exports

(define (sort-symbols xs)
  (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b)))
             xs))

(define env (environment '(vhc runtime primops-int)))

(define exports (environment-symbols env))

(check-equal! "primops-int: 92 exports" 92 (length exports))

(check-equal! "every export starts with prim:" '()
              (filter (lambda (x)
                        (let ([s (symbol->string x)])
                          (not (and (> (string-length s) 5)
                                    (string=? (substring s 0 5) "prim:")))))
                      exports))

(check-equal! "every export is a procedure" '()
              (filter (lambda (x)
                        (not (procedure? (eval x env))))
                      exports))

;;; Division by zero raises divZero

;; The payload of what (thunk) raises, or 'none when it returns.
(define (raised-payload thunk)
  (guard (c [(haskell-exception? c) (haskell-exception-payload c)]
            [else 'other])
    (thunk)
    'none))

(for-each
 (lambda (name+proc)
   (check-equal! (format "~a by 0 raises divZero" (car name+proc)) 'divZero
                 (raised-payload (lambda () ((cdr name+proc) 7 0)))))
 (list (cons "quotInt#" prim:quotInt^) (cons "remInt#" prim:remInt^)
       (cons "quotRemInt#" prim:quotRemInt^)
       (cons "quotWord#" prim:quotWord^) (cons "remWord#" prim:remWord^)
       (cons "quotRemWord#" prim:quotRemWord^)
       (cons "quotInt64#" prim:quotInt64^) (cons "remInt64#" prim:remInt64^)
       (cons "quotWord64#" prim:quotWord64^) (cons "remWord64#" prim:remWord64^)))

(check-equal! "0 quot 0 raises" 'divZero (raised-payload (lambda () (prim:quotInt^ 0 0))))

;;; minBound quot -1 wraps

(check-equal! "minBound quot -1" int-min (prim:quotInt^ int-min -1))
(check-equal! "minBound rem -1" 0 (prim:remInt^ int-min -1))
(check-equal! "minBound quotRem -1" (list int-min 0)
              (call-with-values (lambda () (prim:quotRemInt^ int-min -1)) list))
(check-equal! "minBound quotInt64 -1" int-min (prim:quotInt64^ int-min -1))
(check-equal! "minBound remInt64 -1" 0 (prim:remInt64^ int-min -1))

;;; Silly shifts give 0

(define silly-counts (list -1 -64 64 65 100 (expt 2 62) (- (expt 2 62))))

(for-each
 (lambda (name+proc)
   (for-each
    (lambda (a)
      (for-each
       (lambda (n)
         (check-equal! (format "~a ~a by ~a" (car name+proc) a n) 0
                       ((cdr name+proc) a n)))
       silly-counts))
    '(1 -1 7)))
 (list (cons "uncheckedIShiftL#" prim:uncheckedIShiftL^)
       (cons "uncheckedIShiftRA#" prim:uncheckedIShiftRA^)
       (cons "uncheckedIShiftRL#" prim:uncheckedIShiftRL^)
       (cons "uncheckedIShiftL64#" prim:uncheckedIShiftL64^)
       (cons "uncheckedIShiftRA64#" prim:uncheckedIShiftRA64^)
       (cons "uncheckedIShiftRL64#" prim:uncheckedIShiftRL64^)))

(for-each
 (lambda (name+proc)
   (for-each
    (lambda (n)
      (check-equal! (format "~a by ~a" (car name+proc) n) 0 ((cdr name+proc) 7 n)))
    silly-counts))
 (list (cons "uncheckedShiftL#" prim:uncheckedShiftL^)
       (cons "uncheckedShiftRL#" prim:uncheckedShiftRL^)
       (cons "uncheckedShiftL64#" prim:uncheckedShiftL64^)
       (cons "uncheckedShiftRL64#" prim:uncheckedShiftRL64^)))

;;; chr# of a bad code point

(check-equal! "chr# keeps a bad code point" #x110000 (prim:chr^ #x110000))
(check-equal! "chr# keeps -1" -1 (prim:chr^ -1))

;;; Canonical results

;; Is x an Int# value: in range, and a fixnum when it fits one?
(define (int-value? x)
  (and (exact? x) (integer? x) (<= int-min x int-max)
       (or (fixnum? x) (not (<= (most-negative-fixnum) x (most-positive-fixnum))))))

(define (word-value? x)
  (and (exact? x) (integer? x) (<= 0 x word-max)
       (or (fixnum? x) (> x (most-positive-fixnum)))))

(check-equal! "maxBound +# 1" int-min (prim:+^ int-max 1))
(check-equal! "minBound -# 1" int-max (prim:-^ int-min 1))
(check-equal! "maxBound *# maxBound" 1 (prim:*^ int-max int-max))
(check-equal! "negateInt# minBound" int-min (prim:negateInt^ int-min))
(check-equal! "maxBound plusWord# 1" 0 (prim:plusWord^ word-max 1))
(check-equal! "0 minusWord# 1" word-max (prim:minusWord^ 0 1))
(check-equal! "not# 0" word-max (prim:not^ 0))
(check-equal! "int2Word# -1" word-max (prim:int2Word^ -1))
(check-equal! "word2Int# maxBound" -1 (prim:word2Int^ word-max))
(check-equal! "uncheckedIShiftRL# -1 by 0" -1 (prim:uncheckedIShiftRL^ -1 0))
(check-equal! "uncheckedIShiftRL# -1 by 1" int-max (prim:uncheckedIShiftRL^ -1 1))
(check-equal! "narrow8Int# 2^64+255" -1 (prim:narrow8Int^ (+ (expt 2 64) 255)))

(define ints (list int-min (+ int-min 1) (- (expt 2 60)) -1 0 1 (expt 2 60) int-max))
(define words (list 0 1 (expt 2 60) (expt 2 63) word-max))

(for-each
 (lambda (name+proc)
   (for-each
    (lambda (a)
      (for-each
       (lambda (b)
         (check! (format "~a ~a ~a: canonical" (car name+proc) a b)
                 (int-value? ((cdr name+proc) a b))))
       ints))
    ints))
 (list (cons "+#" prim:+^) (cons "-#" prim:-^) (cons "*#" prim:*^)
       (cons "andI#" prim:andI^) (cons "xorI#" prim:xorI^)))

(for-each
 (lambda (name+proc)
   (for-each
    (lambda (a)
      (for-each
       (lambda (b)
         (check! (format "~a ~a ~a: canonical" (car name+proc) a b)
                 (word-value? ((cdr name+proc) a b))))
       words))
    words))
 (list (cons "plusWord#" prim:plusWord^) (cons "minusWord#" prim:minusWord^)
       (cons "timesWord#" prim:timesWord^) (cons "xor#" prim:xor^)))

(check! "1 +# 2 is a fixnum" (fixnum? (prim:+^ 1 2)))
(check! "small wrap gives a fixnum" (fixnum? (prim:+^ int-max int-min)))
(check-equal! "comparisons give 1" 1 (prim:<^ 1 2))
(check-equal! "comparisons give 0" 0 (prim:<^ 2 1))
(check-equal! "/=# is 0 on equal" 0 (prim:/=^ 5 5))

;;; quotRem gives two values

(check-equal! "quotRemInt#: two values" '(-3 -1)
              (call-with-values (lambda () (prim:quotRemInt^ -7 2)) list))
(check-equal! "quotRemWord#: two values" '(3 1)
              (call-with-values (lambda () (prim:quotRemWord^ 7 2)) list))

;;; Inlining (both variants): a hard check on a hot set

;; Does the s-expression x hold a symbol whose name starts with
;; prim:? By name, since a call that is not inlined shows up as a
;; gensym, like ($top-level-value '#{prim:+^ ...}). Any prim: name
;; counts: an alias may show up as the procedure it names.
(define (holds-prim? x)
  (cond
    [(symbol? x)
     (let ([s (symbol->string x)])
       (and (>= (string-length s) 5) (string=? (substring s 0 5) "prim:")))]
    [(pair? x) (or (holds-prim? (car x)) (holds-prim? (cdr x)))]
    [else #f]))

;; The number of arguments f takes (a one-bit mask).
(define (arity f)
  (- (bitwise-length (procedure-arity-mask f)) 1))

;; Is a call to the export sym inlined at optimize level n?
(define (inlined? sym n)
  (let* ([f (eval sym env)]
         [args (map (lambda (i) (string->symbol (format "x~a" i))) (iota (arity f)))]
         [code (parameterize ([optimize-level n])
                 (expand/optimize
                  `(lambda ,args (import (vhc runtime primops-int)) (,sym ,@args))))])
    (not (holds-prim? code))))

(check! "inline: a call that stays is seen" (not (inlined? 'prim:quotInt^ 2)))

;; Codegen relies on these being inlined (docs/runtime.md).
(define hot-set
  '(prim:+^ prim:-^ prim:*^ prim:andI^ prim:orI^ prim:xorI^ prim:notI^
    prim:>^ prim:>=^ prim:==^ prim:/=^ prim:<^ prim:<=^
    prim:gtWord^ prim:geWord^ prim:eqWord^ prim:neWord^ prim:ltWord^ prim:leWord^
    prim:gtChar^ prim:geChar^ prim:eqChar^ prim:neChar^ prim:ltChar^ prim:leChar^))

(for-each
 (lambda (n)
   (for-each
    (lambda (sym)
      (check! (format "inline ~a: ~a" n sym) (inlined? sym n)))
    hot-set)
   (printf "inline ~a: calls: ~a\n" n
           (sort-symbols (filter (lambda (s) (not (inlined? s n))) exports))))
 '(2 3))
