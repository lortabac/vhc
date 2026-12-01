;;; Makes the edited copies of (vhc runtime primops-int) for spike S3
;;; (S06.T02), variants guarded, guarded-tlv and nowrap:
;;;   scheme -q --script rt-edit.ss MODE IN.sls OUT.sls
;;; IN is vhc/runtime/primops-int.sls. regen.sh runs this into
;;; scratch and diffs it against variants/rt/.
;;;
;;; Each op in `guarded` gets a new body: a fixnum test, then plain fx
;;; ops, else a call to the slow path. The new body reaches the slow
;;; path through a fixed symbol, %vhc-rt:NAME: a call to a procedure
;;; of the same library would stop Chez inlining the body into other
;;; libraries (README, "Inlining"). The library's last forms set the
;;; symbols, when the library is invoked. MODE picks how:
;;;   sys  (#%$top-level-value 'S) and #%$set-top-level-value!: Chez's
;;;        system procedures (the symbol's value slot; one load)
;;;   tlv  (top-level-value 'S) and set-top-level-value!: the
;;;        documented ones (the interaction environment)
;;; The slow path is:
;;; - for the ops that wrap (+ - * and Word's): the wrap of the raw
;;;   result r, as IN's code does it inline: %wrap-int, %wrap-word;
;;; - for the others: IN's procedure, unchanged, renamed %slow:NAME.
;;; The names start with % so they can't clash with a Haskell name in
;;; the top-level environment (codegen's temporaries do the same).
;;;
;;; MODE nowrap is another edit: only Int# + and - change, to the
;;; bodies in `nowrap` (no symbol, no slow procedure).
;;;
;;; The output has no comments (read drops them): the header says so.
;;; Exit 0 ok, 2 bad usage or a define this script does not find.

(define (die msg)
  (display (string-append "rt-edit.ss: " msg "\n") (current-error-port))
  (exit 2))

;; NAME, args, then the fast body. SLOW stands for a call of the
;; slow procedure, WRAP-INT and WRAP-WORD for the wraps.
;; Rules for the bodies:
;; - Int# values are in [-2^63, 2^63), Word# in [0, 2^64). A fixnum
;;   (61 bits) is always in range, so a fixnum result needs no wrap.
;; - quot and rem: the fast path wants a fixnum divisor > 0. Then
;;   fxquotient can't overflow (minBound quot -1) or divide by 0.
;; - Left shifts: fxsll/wraparound wraps at 61 bits, so the result is
;;   checked by shifting it back.
;; - Right shifts of a fixnum by 61..63 give what a shift by 60
;;   gives (0 or -1), so the count is capped at 60.
(define guarded
  '((prim:+^ (a b) (let ([r (+ a b)]) (if (fixnum? r) r (WRAP-INT r))))
    (prim:-^ (a b) (let ([r (- a b)]) (if (fixnum? r) r (WRAP-INT r))))
    (prim:*^ (a b) (let ([r (* a b)]) (if (fixnum? r) r (WRAP-INT r))))
    (prim:quotInt^ (a b)
      (if (and (fixnum? b) (fx> b 0) (fixnum? a)) (fxquotient a b) (SLOW a b)))
    (prim:remInt^ (a b)
      (if (and (fixnum? b) (fx> b 0) (fixnum? a)) (fxremainder a b) (SLOW a b)))
    (prim:quotRemInt^ (a b)
      (if (and (fixnum? b) (fx> b 0) (fixnum? a))
          (values (fxquotient a b) (fxremainder a b))
          (SLOW a b)))
    (prim:uncheckedIShiftL^ (a n)
      (if (and (fixnum? a) (fixnum? n) (fx<= 0 n 60))
          (let ([r (fxsll/wraparound a n)]) (if (fx= (fxsra r n) a) r (SLOW a n)))
          (SLOW a n)))
    (prim:uncheckedIShiftRA^ (a n)
      (if (and (fixnum? a) (fixnum? n) (fx<= 0 n 63)) (fxsra a (fxmin n 60)) (SLOW a n)))
    (prim:uncheckedIShiftRL^ (a n)
      (if (and (fixnum? a) (fx>= a 0) (fixnum? n) (fx<= 0 n 63))
          (fxsrl a (fxmin n 60))
          (SLOW a n)))
    (prim:plusWord^ (a b)
      (let ([r (+ a b)]) (if (and (fixnum? r) (fx>= r 0)) r (WRAP-WORD r))))
    (prim:minusWord^ (a b)
      (let ([r (- a b)]) (if (and (fixnum? r) (fx>= r 0)) r (WRAP-WORD r))))
    (prim:timesWord^ (a b)
      (let ([r (* a b)]) (if (and (fixnum? r) (fx>= r 0)) r (WRAP-WORD r))))
    (prim:quotWord^ (a b)
      (if (and (fixnum? a) (fixnum? b) (fx> b 0)) (fxquotient a b) (SLOW a b)))
    (prim:remWord^ (a b)
      (if (and (fixnum? a) (fixnum? b) (fx> b 0)) (fxremainder a b) (SLOW a b)))
    (prim:quotRemWord^ (a b)
      (if (and (fixnum? a) (fixnum? b) (fx> b 0))
          (values (fxquotient a b) (fxremainder a b))
          (SLOW a b)))
    ;; A Word# fixnum is >= 0, so r = a * 2^n exactly when shifting
    ;; back gives a (and then r >= 0 too).
    (prim:uncheckedShiftL^ (a n)
      (if (and (fixnum? a) (fixnum? n) (fx<= 0 n 60))
          (let ([r (fxsll/wraparound a n)]) (if (fx= (fxsra r n) a) r (SLOW a n)))
          (SLOW a n)))
    (prim:uncheckedShiftRL^ (a n)
      (if (and (fixnum? a) (fixnum? n) (fx<= 0 n 63))
          (fxsrl a (fxmin n 60))
          (SLOW a n)))))

;; Int# + and - with no wrap test on the fast path: a fixnum plus or
;; minus a fixnum is always in [-2^63, 2^63), so (+ a b) is the
;; answer as it is. Other args take IN's body (read from IN by
;; nowrap-body): the generic op, then the wrap. NAME . OP.
(define nowrap '((prim:+^ . +) (prim:-^ . -)))

;; "prim:quotInt^" -> the symbol PREFIX + "quotInt^".
(define (renamed prefix name)
  (let ([s (symbol->string name)])
    (string->symbol (string-append prefix (substring s 5 (string-length s))))))

(define (slow-name name) (renamed "%slow:" name))
(define (top-name name) (renamed "%vhc-rt:" name))

;; sys or tlv (see the header).
(define mode 'sys)

;; The form that reads the symbol sym.
(define (read-top sym)
  (if (eq? mode 'sys)
      `(#%$top-level-value ',sym)
      `(top-level-value ',sym)))

;; The form that sets the symbol sym to e.
(define (set-top sym e)
  (if (eq? mode 'sys)
      `(#%$set-top-level-value! ',sym ,e)
      `(set-top-level-value! ',sym ,e)))

;; x with SLOW, WRAP-INT and WRAP-WORD calls made calls through their
;; symbols.
(define (fill-slow name x)
  (cond
    [(and (pair? x) (memq (car x) '(SLOW WRAP-INT WRAP-WORD)))
     (let ([sym (case (car x)
                  [(SLOW) (top-name name)]
                  [(WRAP-INT) '%vhc-rt:wrap-int]
                  [else '%vhc-rt:wrap-word])])
       `(,(read-top sym) ,@(cdr x)))]
    [(pair? x) (cons (fill-slow name (car x)) (fill-slow name (cdr x)))]
    [else x]))

;; Does x call SLOW?
(define (calls-slow? x)
  (cond
    [(eq? x 'SLOW) #t]
    [(pair? x) (or (calls-slow? (car x)) (calls-slow? (cdr x)))]
    [else #f]))

;; (define (name . args) body ...) of name in the body forms, or die.
(define (find-define name forms)
  (or (find (lambda (f)
              (and (pair? f) (eq? (car f) 'define) (pair? (cadr f))
                   (eq? (car (cadr f)) name)))
            forms)
      (die (format "no (define (~a ...)) in the input" name))))

;; The wraps of Note [Wrapping] in primops-int.sls.
(define wrap-defines
  '((define (%wrap-int r) (- (logand (+ r two63) word-mask) two63))
    (define (%wrap-word r) (logand r word-mask))))

;; The body forms, edited:
;; - each define of `guarded` is replaced by its new body;
;; - if that body calls SLOW, IN's define comes first, renamed;
;; - then the wraps, and the forms that set the symbols.
(define (edit-body forms)
  (for-each (lambda (g) (find-define (car g) forms)) guarded)
  (let ([new (apply append
                    (map (lambda (f)
                           (let ([g (and (pair? f) (eq? (car f) 'define) (pair? (cadr f))
                                         (assq (car (cadr f)) guarded))])
                             (cond
                               [(not g) (list f)]
                               [(calls-slow? (caddr g))
                                (list `(define (,(slow-name (car g)) ,@(cdr (cadr f)))
                                         ,@(cddr f))
                                      `(define (,(car g) ,@(cadr g))
                                         ,(fill-slow (car g) (caddr g))))]
                               [else
                                (list `(define (,(car g) ,@(cadr g))
                                         ,(fill-slow (car g) (caddr g))))])))
                         forms))])
    (append new
            wrap-defines
            (list (set-top '%vhc-rt:wrap-int '%wrap-int)
                  (set-top '%vhc-rt:wrap-word '%wrap-word))
            (map (lambda (g) (set-top (top-name (car g)) (slow-name (car g))))
                 (filter (lambda (g) (calls-slow? (caddr g))) guarded)))))

;; The body forms with the defines of `nowrap` replaced: (define (NAME
;; a b) IN-BODY) becomes (define (NAME a b) (if (and (fixnum? a)
;; (fixnum? b)) (OP a b) IN-BODY)).
(define (nowrap-body forms)
  (for-each (lambda (g)
              (let ([f (find-define (car g) forms)])
                (unless (and (= (length (cadr f)) 3) (= (length f) 3))
                  (die (format "~a: not (define (~a a b) BODY)" (car g) (car g))))))
            nowrap)
  (map (lambda (f)
         (let ([g (and (pair? f) (eq? (car f) 'define) (pair? (cadr f))
                       (assq (car (cadr f)) nowrap))])
           (if g
               (let ([a (cadr (cadr f))] [b (caddr (cadr f))])
                 `(define ,(cadr f)
                    (if (and (fixnum? ,a) (fixnum? ,b)) (,(cdr g) ,a ,b) ,(caddr f))))
               f)))
       forms))

(define (main in out)
  (let ([lib (call-with-input-file in read)])
    (unless (and (pair? lib) (eq? (car lib) 'library) (>= (length lib) 4)
                 (pair? (caddr lib)) (eq? (car (caddr lib)) 'export)
                 (pair? (cadddr lib)) (eq? (car (cadddr lib)) 'import))
      (die "the input is not (library NAME (export ...) (import ...) BODY ...)"))
    (let ([new `(library ,(cadr lib) ,(caddr lib) ,(cadddr lib)
                  ,@(if (eq? mode 'nowrap)
                        (nowrap-body (cddddr lib))
                        (edit-body (cddddr lib))))])
      (call-with-output-file out
        (lambda (p)
          (display ";;; Made by spikes/s3-int64/variants/rt-edit.ss from\n" p)
          (display ";;; vhc/runtime/primops-int.sls, mode " p)
          (display mode p)
          (display ": the comments are gone. Do not edit.\n" p)
          ;; #%$ names need Chez's reader mode (.sls files are r6rs).
          (when (eq? mode 'sys) (display "#!chezscheme\n" p))
          (pretty-print new p))
        'replace))))

(let ([args (cdr (command-line))])
  (unless (and (= (length args) 3)
               (memp (lambda (m) (string=? m (car args))) '("sys" "tlv" "nowrap")))
    (die "usage: rt-edit.ss sys|tlv|nowrap IN.sls OUT.sls"))
  (set! mode (string->symbol (car args)))
  (main (cadr args) (caddr args)))
