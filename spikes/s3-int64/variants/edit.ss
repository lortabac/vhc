;;; Makes the variant files of spike S3 from the baselines (S06.T02).
;;;   scheme -q --script edit.ss BASELINE-DIR OUT-DIR
;;; Reads BASELINE-DIR/{S3Fast,S3Slow,S3Op,S3Float}.ss and writes into
;;; OUT-DIR:
;;;   S3Fast.fx.ss, S3Slow.fx.ss, S3Op.fx.ss   variant (b): every int
;;;     primop call is an explicit #3% fx form (table fx-forms), and
;;;     every integer literal outside the fixnum range is wrapped to 61
;;;     bits. That is plain fx arithmetic: the lower bound of the
;;;     fast path, and a 61-bit model on the slow kernels.
;;;   S3Fast.fx-CLASS.ss   the knights-arith breakdown: only the
;;;     primops of one class (table classes: arith, cmp, div, load,
;;;     logic) get their fx form, the rest stay calls of the runtime.
;;;     Each says how much of the base/fx gap that class makes.
;;;   S3Float.noflsingle.ss   variant (d): the Float# ops are the
;;;     Double# ones (no flsingle after each op).
;;; regen.sh runs it into scratch and diffs the result against
;;; variants/. The forms are printed with pretty-print, as
;;; --dump-scheme does, so `diff baseline/X.ss variants/X.V.ss` shows
;;; only the edit. Each file starts with a comment that names its
;;; edit.
;;;
;;; The fx Word# loads read two 32-bit halves, high one at +4: that is
;;; little endian (x86-64, the only target here).
;;; Exit 0 ok, 2 bad usage, a prim: call left in an fx file (a
;;; primop this table does not know: add it), or an edit that changes
;;; nothing (codegen changed: fix the edit).

(define (die msg)
  (display (string-append "edit.ss: " msg "\n") (current-error-port))
  (exit 2))

;; new, the forms of variant name made from the forms old. Dies if
;; they are equal.
(define (edited name new old)
  (when (equal? new old)
    (die (string-append name ": the edit changes nothing (codegen changed: fix it)")))
  new)

(define (read-forms path)
  (unless (file-exists? path) (die (string-append "no such file: " path)))
  (call-with-input-file path
    (lambda (p)
      (let loop ([acc '()])
        (let ([x (read p)])
          (if (eof-object? x) (reverse acc) (loop (cons x acc))))))))

(define (write-forms path header forms)
  (call-with-output-file path
    (lambda (p)
      (for-each (lambda (l) (display ";;; " p) (display l p) (newline p)) header)
      (for-each (lambda (f) (pretty-print f p)) forms))
    'replace))

;; x with each part rewritten by f, bottom up: f gets each list or
;; atom after its parts were rewritten.
(define (rewrite f x)
  (cond
    [(list? x) (f (map (lambda (y) (rewrite f y)) x))]
    [(pair? x) (cons (rewrite f (car x)) (rewrite f (cdr x)))]
    [else (f x)]))

;; Does x hold a symbol whose name starts with "prim:"?
(define (holds-prim? x)
  (cond
    [(symbol? x)
     (let ([s (symbol->string x)])
       (and (>= (string-length s) 5) (string=? (substring s 0 5) "prim:")))]
    [(pair? x) (or (holds-prim? (car x)) (holds-prim? (cdr x)))]
    [else #f]))

;;; fx

;; 61-bit wrap, as fx+/wraparound.
(define (s61 v)
  (let ([two60 (expt 2 60)] [two61 (expt 2 61)])
    (- (mod (+ v two60) two61) two60)))

(define (binary op) (lambda (a b) `(,op ,a ,b)))
(define (compare op) (lambda (a b) `(if (,op ,a ,b) 1 0)))
(define (identity a) a)

;; A Word# load in fx: the 64-bit word's low 61 bits, sign-extended
;; from bit 60, from its two 32-bit halves. %o starts with % like
;; codegen's own temporaries, so it can't clash with a Haskell name.
(define (word-load b i)
  `(let ([%o (#3%fx* ,i 8)])
     (#3%fxlogor (#3%fxsll/wraparound (#3%bytevector-u32-native-ref ,b (#3%fx+ %o 4)) 32)
                 (#3%bytevector-u32-native-ref ,b %o))))

;; The int primops the kernels call, and their fx form.
(define fx-forms
  `((prim:+^ . ,(binary '#3%fx+/wraparound))
    (prim:-^ . ,(binary '#3%fx-/wraparound))
    (prim:*^ . ,(binary '#3%fx*/wraparound))
    (prim:plusWord^ . ,(binary '#3%fx+/wraparound))
    (prim:minusWord^ . ,(binary '#3%fx-/wraparound))
    (prim:timesWord^ . ,(binary '#3%fx*/wraparound))
    (prim:plusWord64^ . ,(binary '#3%fx+/wraparound))
    (prim:timesWord64^ . ,(binary '#3%fx*/wraparound))
    (prim:quotInt^ . ,(binary '#3%fxquotient))
    (prim:remInt^ . ,(binary '#3%fxremainder))
    (prim:quotWord^ . ,(binary '#3%fxquotient))
    (prim:remWord^ . ,(binary '#3%fxremainder))
    (prim:andI^ . ,(binary '#3%fxlogand))
    (prim:orI^ . ,(binary '#3%fxlogior))
    (prim:xorI^ . ,(binary '#3%fxlogxor))
    (prim:and^ . ,(binary '#3%fxlogand))
    (prim:and64^ . ,(binary '#3%fxlogand))
    (prim:or64^ . ,(binary '#3%fxlogior))
    (prim:xor64^ . ,(binary '#3%fxlogxor))
    (prim:notI^ . ,(lambda (a) `(#3%fxlognot ,a)))
    (prim:not^ . ,(lambda (a) `(#3%fxlognot ,a)))
    (prim:not64^ . ,(lambda (a) `(#3%fxlognot ,a)))
    (prim:uncheckedIShiftL^ . ,(binary '#3%fxsll/wraparound))
    (prim:uncheckedShiftL^ . ,(binary '#3%fxsll/wraparound))
    (prim:uncheckedShiftL64^ . ,(binary '#3%fxsll/wraparound))
    (prim:uncheckedIShiftRA^ . ,(binary '#3%fxsra))
    (prim:uncheckedIShiftRL^ . ,(binary '#3%fxsrl))
    (prim:uncheckedShiftRL^ . ,(binary '#3%fxsrl))
    (prim:uncheckedShiftRL64^ . ,(binary '#3%fxsrl))
    (prim:==^ . ,(compare '#3%fx=))
    (prim:/=^ . ,(lambda (a b) `(if (#3%fx= ,a ,b) 0 1)))
    (prim:<^ . ,(compare '#3%fx<))
    (prim:<=^ . ,(compare '#3%fx<=))
    (prim:>^ . ,(compare '#3%fx>))
    (prim:>=^ . ,(compare '#3%fx>=))
    (prim:geWord^ . ,(compare '#3%fx>=))
    (prim:leWord^ . ,(compare '#3%fx<=))
    (prim:intToInt64^ . ,identity)
    (prim:int64ToWord64^ . ,identity)
    (prim:word64ToWord^ . ,identity)
    (prim:word2Int^ . ,identity)
    (prim:indexIntArray^
     . ,(lambda (b i) `(#3%bytevector-s64-native-ref ,b (#3%fx* ,i 8))))
    (prim:indexWordArray^ . ,word-load)
    (prim:indexWord64Array^ . ,word-load)))

;; The fx form of x (a part of the code, its parts already done).
;; The args of a primop call are atoms in the dump (codegen binds the
;; rest with let), so a form may use one twice.
(define (to-fx x)
  (cond
    [(and (pair? x) (assq (car x) fx-forms)) => (lambda (p) (apply (cdr p) (cdr x)))]
    [(and (integer? x) (exact? x) (not (fixnum? x))) (s61 x)]
    [else x]))

;; The classes of the breakdown: each is a part of fx-forms. Every
;; key of fx-forms is in one class (main checks it).
(define classes
  '(("arith" prim:+^ prim:-^ prim:*^ prim:plusWord^ prim:minusWord^ prim:timesWord^
     prim:plusWord64^ prim:timesWord64^)
    ("cmp" prim:==^ prim:/=^ prim:<^ prim:<=^ prim:>^ prim:>=^ prim:geWord^ prim:leWord^)
    ("div" prim:quotInt^ prim:remInt^ prim:quotWord^ prim:remWord^)
    ("load" prim:indexIntArray^ prim:indexWordArray^ prim:indexWord64Array^)
    ("logic" prim:andI^ prim:orI^ prim:xorI^ prim:and^ prim:and64^ prim:or64^ prim:xor64^
     prim:notI^ prim:not^ prim:not64^ prim:uncheckedIShiftL^ prim:uncheckedShiftL^
     prim:uncheckedShiftL64^ prim:uncheckedIShiftRA^ prim:uncheckedIShiftRL^
     prim:uncheckedShiftRL^ prim:uncheckedShiftRL64^ prim:intToInt64^ prim:int64ToWord64^
     prim:word64ToWord^ prim:word2Int^)))

;; to-fx for the primops in names only. No literal changes: S3Fast has
;; none beyond the fixnum range.
(define (to-fx-only names)
  (lambda (x)
    (cond
      [(and (pair? x) (memq (car x) names) (assq (car x) fx-forms))
       => (lambda (p) (apply (cdr p) (cdr x)))]
      [else x])))

;;; noflsingle

(define float-to-double
  '((prim:plusFloat^ . prim:+^^) (prim:minusFloat^ . prim:-^^)
    (prim:timesFloat^ . prim:*^^) (prim:gtFloat^ . prim:>^^)
    (prim:int2Float^ . prim:int2Double^)))

(define (to-double x)
  (cond
    [(and (symbol? x) (assq x float-to-double)) => cdr]
    [else x]))

;;; Main

(define (fx-variant in out m)
  (let* ([old (read-forms (string-append in "/" m ".ss"))]
         [forms (edited (string-append m ".fx") (map (lambda (f) (rewrite to-fx f)) old)
                        old)])
    (when (holds-prim? forms) (die (string-append m ": a prim: call is left")))
    (write-forms (string-append out "/" m ".fx.ss")
                 (list (string-append "Variant fx of baseline/" m
                                      ".ss (made by edit.ss).")
                       "Every int primop call is the #3% fx form of edit.ss's fx-forms,"
                       "and integer literals beyond the fixnum range wrap to 61 bits:"
                       "plain fixnum arithmetic. Rows: s3.*.fx.")
                 forms)))

(define (class-variant in out c)
  (let ([old (read-forms (string-append in "/S3Fast.ss"))])
    (write-forms (string-append out "/S3Fast.fx-" (car c) ".ss")
                 (list (string-append "Variant fx-" (car c)
                                      " of baseline/S3Fast.ss (made by edit.ss).")
                       (string-append "Only the " (car c)
                                      " primops of edit.ss's classes get")
                       "their #3% fx form. Rows: s3.fast.knights-arith.*.fx-CLASS.")
                 (edited (string-append "S3Fast.fx-" (car c))
                         (map (lambda (f) (rewrite (to-fx-only (cdr c)) f)) old)
                         old))))

(define (main in out)
  (for-each (lambda (p)
              (unless (exists (lambda (c) (memq (car p) (cdr c))) classes)
                (die (format "~a is in no class" (car p)))))
            fx-forms)
  (for-each (lambda (m) (fx-variant in out m)) '("S3Fast" "S3Slow" "S3Op"))
  (for-each (lambda (c) (class-variant in out c)) classes)
  (let ([old (read-forms (string-append in "/S3Float.ss"))])
    (write-forms (string-append out "/S3Float.noflsingle.ss")
                 '("Variant noflsingle of baseline/S3Float.ss (made by edit.ss)."
                   "plusFloat#, minusFloat#, timesFloat#, gtFloat#, int2Float# call"
                   "their Double# procedures: no flsingle after each op. Only the"
                   "mandelF loops call them. Rows: s3.float.mandel-f.noflsingle.*.")
                 (edited "S3Float.noflsingle" (map (lambda (f) (rewrite to-double f)) old)
                         old))))

(let ([args (cdr (command-line))])
  (unless (= (length args) 2) (die "usage: edit.ss BASELINE-DIR OUT-DIR"))
  (main (car args) (cadr args)))
