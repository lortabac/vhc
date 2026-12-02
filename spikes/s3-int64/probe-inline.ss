;;; Which int primops does Chez inline into a caller, for spike S3
;;; (S06.T02)? Run against a runtime root (its .so files, compiled
;;; from files: that is what generated code sees):
;;;   scheme --libdirs ROOT... --script probe-inline.ss NAME [SET]
;;; SET names the ops to check: guarded (the default: the ops of
;;; rt-edit.ss's `guarded`) or nowrap (Int# + and -).
;;; The check is tests/unit/rt-primops.ss's inlined?: expand/optimize a call in a
;;; lambda, at level 2 and 3, and look for a prim: name in the output.
;;; Prints, for each level:
;;;   NAME lN calls: (the exports of primops-int that stay calls)
;;;   NAME lN guarded-calls: (the ops of SET that stay calls)
;;;   NAME lN via-top-level: (the ops of SET whose inlined code
;;;     reaches its slow path through (top-level-value '%vhc-rt:...))
;;;   NAME all-inlined: yes (every op of SET is inlined at both
;;;     levels) or no
;;; and writes the expansion of each op of SET at level 3 to stdout
;;; after a line "expansions". Exit 0, or 2 on a setup error.
(import (chezscheme))

;; The ops variants/rt-edit.ss rewrites (its `guarded` list), plus
;; the 64-bit aliases the kernels call.
(define guarded
  '(prim:+^ prim:-^ prim:*^ prim:quotInt^ prim:remInt^ prim:quotRemInt^
    prim:uncheckedIShiftL^ prim:uncheckedIShiftRA^ prim:uncheckedIShiftRL^
    prim:plusWord^ prim:minusWord^ prim:timesWord^
    prim:quotWord^ prim:remWord^ prim:quotRemWord^
    prim:uncheckedShiftL^ prim:uncheckedShiftRL^
    prim:plusWord64^ prim:subWord64^ prim:timesWord64^
    prim:uncheckedShiftL64^ prim:uncheckedShiftRL64^))

(define nowrap '(prim:+^ prim:-^))

;; The environment of primops-int, set by main.
(define env #f)

;; Does x hold a symbol whose name starts with prefix?
(define (holds? prefix x)
  (cond
    [(symbol? x)
     (let ([s (symbol->string x)] [n (string-length prefix)])
       (and (>= (string-length s) n) (string=? (substring s 0 n) prefix)))]
    [(pair? x) (or (holds? prefix (car x)) (holds? prefix (cdr x)))]
    [else #f]))

(define (arity f)
  (- (bitwise-length (procedure-arity-mask f)) 1))

;; The expand/optimize of a call to sym at level n.
(define (expansion sym n)
  (let* ([f (eval sym env)]
         [args (map (lambda (i) (string->symbol (format "x~a" i))) (iota (arity f)))])
    (parameterize ([optimize-level n])
      (expand/optimize
       `(lambda ,args
          (import (vhc runtime primops-int))
          (,sym ,@args))))))

(define (inlined? sym n) (not (holds? "prim:" (expansion sym n))))

(define (library-exports-sorted)
  (sort (lambda (a b) (string<? (symbol->string a) (symbol->string b)))
        (library-exports '(vhc runtime primops-int))))

(define (usage)
  (display "usage: probe-inline.ss NAME [guarded|nowrap]\n" (current-error-port))
  (exit 2))

(define (main args)
  (let* ([name (if (memv (length args) '(1 2)) (car args) (usage))]
         [ops (cond
                [(null? (cdr args)) guarded]
                [(string=? (cadr args) "guarded") guarded]
                [(string=? (cadr args) "nowrap") nowrap]
                [else (usage)])])
    (set! env (environment '(vhc runtime primops-int)))
    (let ([all-inlined? #t])
      (for-each
       (lambda (n)
         (let ([missed (filter (lambda (s) (not (inlined? s n))) ops)])
           (unless (null? missed) (set! all-inlined? #f))
           (printf "~a l~a calls: ~a\n" name n
                   (filter (lambda (s) (not (inlined? s n))) (library-exports-sorted)))
           (printf "~a l~a guarded-calls: ~a\n" name n missed)
           (printf "~a l~a via-top-level: ~a\n" name n
                   (filter (lambda (s)
                             (and (inlined? s n) (holds? "%vhc-rt:" (expansion s n))))
                           ops))))
       '(2 3))
      (printf "~a all-inlined: ~a\n" name (if all-inlined? "yes" "no"))
      (printf "expansions\n")
      (for-each (lambda (s)
                  (printf ";; ~a\n" s)
                  (pretty-print (expansion s 3)))
                ops)
      (exit 0))))

;; Any error is exit 2.
(guard (c [else
           (display "probe-inline.ss: " (current-error-port))
           (display-condition c (current-error-port))
           (newline (current-error-port))
           (exit 2)])
  (main (cdr (command-line))))
