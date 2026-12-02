;;; The source of kernels/S3Op.vcore (spike S3, S06.T02). regen.sh
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; Module S3Op: one loop per primop, for the per-op rows. Step i
;;; reads a = element i & mask of arr, computes r = a OP b (b a loop
;;; argument), and adds r & 1023 to acc. The fold is the same in
;;; every variant. The load loops do the same without the op: the
;;; floor. Three copies A, B, C of each loop.
(import (chezscheme) (tests core-src) (s3 decls))

;; set-module! returns nothing: the define is only there because a
;; body can't have an expression before its defines.
(define module-set (set-module! "S3Op"))

(define copies '("A" "B" "C"))

(define (count-down done step)
  `(case* n int (default ,step) (int 0 ,done)))

;; A loop over Int# elements: name, the op's expr of a and b.
(define (int-loop name op copy)
  (let ([self (string-append name copy)])
    (deftop! self '((n int) (i int) (arr ba) (mask int) (b int) (acc int)) 'int
      (count-down 'acc
        `(let ((a int (prim "indexIntArray#" arr (prim "andI#" i mask)))
               (r int ,op))
           (call ,self (prim "-#" n 1) (prim "+#" i 1) arr mask b
                 (prim "+#" acc (prim "andI#" r 1023))))))))

;; The same over Word# elements.
(define (word-loop name op copy)
  (let ([self (string-append name copy)])
    (deftop! self '((n int) (i int) (arr ba) (mask int) (b word) (acc int)) 'int
      (count-down 'acc
        `(let ((a word (prim "indexWordArray#" arr (prim "andI#" i mask)))
               (r word ,op))
           (call ,self (prim "-#" n 1) (prim "+#" i 1) arr mask b
                 (prim "+#" acc (prim "word2Int#" (prim "and#" r (lit word 1023))))))))))

;; The Word# loops whose b is an Int# (the shift count).
(define (word-shift-loop name op copy)
  (let ([self (string-append name copy)])
    (deftop! self '((n int) (i int) (arr ba) (mask int) (b int) (acc int)) 'int
      (count-down 'acc
        `(let ((a word (prim "indexWordArray#" arr (prim "andI#" i mask)))
               (r word ,op))
           (call ,self (prim "-#" n 1) (prim "+#" i 1) arr mask b
                 (prim "+#" acc (prim "word2Int#" (prim "and#" r (lit word 1023))))))))))

;; (name loop-maker op), in bench.ss's order.
(define ops
  `(("times" ,int-loop (prim "*#" a b))
    ("plus" ,int-loop (prim "+#" a b))
    ("minus" ,int-loop (prim "-#" a b))
    ("quot" ,int-loop (prim "quotInt#" a b))
    ("rem" ,int-loop (prim "remInt#" a b))
    ("ishl" ,int-loop (prim "uncheckedIShiftL#" a b))
    ("ishra" ,int-loop (prim "uncheckedIShiftRA#" a b))
    ("ishrl" ,int-loop (prim "uncheckedIShiftRL#" a b))
    ("load" ,int-loop a)
    ("shlW" ,word-shift-loop (prim "uncheckedShiftL#" a b))
    ("shrlW" ,word-shift-loop (prim "uncheckedShiftRL#" a b))
    ("timesW" ,word-loop (prim "timesWord#" a b))
    ("plusW" ,word-loop (prim "plusWord#" a b))
    ("minusW" ,word-loop (prim "minusWord#" a b))
    ("notW" ,word-loop (prim "not#" a))
    ("loadW" ,word-loop a)))

`((vhc-core 2)
  (header "main" "S3Op" (flags 1 () ()) () () #t)
  ,@(op-extids '("+#" "-#" "*#" "quotInt#" "remInt#" "andI#" "uncheckedIShiftL#"
                 "uncheckedIShiftRA#" "uncheckedIShiftRL#" "uncheckedShiftL#"
                 "uncheckedShiftRL#" "timesWord#" "plusWord#" "minusWord#" "not#" "and#"
                 "word2Int#" "indexIntArray#" "indexWordArray#"))
  ,@(sorted-extdecls (append ghc-extdecls (map (lambda (d) `(extdecl ,d)) s3-prim-decls)))
  ,@(apply append
           (map (lambda (o)
                  (map (lambda (c) ((cadr o) (car o) (caddr o) c)) copies))
                ops)))
