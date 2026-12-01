;;; Edge test of Int# + and - as a root inlines them (spike S3,
;;; S06.T02). The timed rows never make a fixnum + fixnum leave the
;;; fixnum range, so a wrong nowrap or guarded body would pass them.
;;; This checks prim:+^ and prim:-^ on edge values (the fixnum bounds
;;; and one past them, 2^62, the Int# bounds) against the 64-bit wrap.
;;; From the T02 review's nw.ss. Run against a root:
;;;   scheme --libdirs ROOT... --optimize-level 3 --script edge-test.ss NAME
;;; Prints "NAME edge: N checks ok". Exit 0 ok, 1 a wrong result.
(import (chezscheme))

(define two63 (expt 2 63))
(define two64 (expt 2 64))

;; The 64-bit wrap of r.
(define (wrap r) (- (mod (+ r two63) two64) two63))

;; The ops as generated code calls them, compiled here: Chez inlines
;; the root's bodies into them.
(define plus
  (eval '(lambda (a b) (import (vhc runtime primops-int)) (prim:+^ a b))))
(define minus
  (eval '(lambda (a b) (import (vhc runtime primops-int)) (prim:-^ a b))))

(define edge-values
  (list 0 1 -1 12345 (greatest-fixnum) (least-fixnum)
        (+ (greatest-fixnum) 1) (- (least-fixnum) 1)
        (expt 2 62) (- (expt 2 62)) (- two63 1) (- two63)))

(let ([name (if (= (length (command-line)) 2) (cadr (command-line)) "?")]
      [count 0]
      [bad 0])
  (for-each
   (lambda (a)
     (for-each
      (lambda (b)
        (for-each
         (lambda (f g sym)
           (set! count (+ count 1))
           (unless (= (f a b) (wrap (g a b)))
             (set! bad (+ bad 1))
             (printf "~a edge: ~a ~a ~a gave ~a, want ~a\n" name sym a b (f a b)
                     (wrap (g a b)))))
         (list plus minus) (list + -) '(+ -)))
      edge-values))
   edge-values)
  (if (= bad 0)
      (begin (printf "~a edge: ~a checks ok\n" name count) (exit 0))
      (exit 1)))
