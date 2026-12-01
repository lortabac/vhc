;;; The source of kernels/S3Fast.vcore (spike S3, S06.T02). regen.sh
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; Module S3Fast: fast-path loops, on Int# values that fit a fixnum.
;;; Each loop is in three copies A, B, C (Note [Loop copies] in
;;; spikes/chez-pin/micro.ss). Each takes n (steps), i (start index),
;;; the input arr and mask (its length - 1): step i reads element
;;; i & mask. bench.ss fills arr; model.ss has the same loops in
;;; Scheme.
;;;
;;;   knights  bench/a/knights, one step = one tile t of arr: decode it
;;;            with GHC's divInt#/modInt# bodies (ghc-internal
;;;            Classes.hs, inlined as GHC -O1 would), try the 8
;;;            knight moves (move, canMoveTo: 4 bounds tests, then
;;;            tileIndex and notElem on a visited list), add the free
;;;            moves to acc.
;;;   knightsArith  knights with no notElem: each move that is on the
;;;            board adds its tileIndex. Only int ops: the most a
;;;            knights step can gain from cheaper int ops.
;;;   knightsW the same as knights in Word# (x - 2 at the edge wraps).
;;;   tjLookup bench/a/treejoin's lookupT on a tree of Int# keys
;;;            (tjNew, called untimed by bench.ss): acc + the value
;;;            found (0 if none).
;;;   tjIns    per round: insertT 256 keys of arr into Empty, then
;;;            acc + walk of the tree (the leaves' value xor their path
;;;            code: a wrong tree gives another sum).
(import (chezscheme) (tests core-src) (s3 decls))

;; set-module! returns nothing: the define is only there because a
;; body can't have an expression before its defines.
(define module-set (set-module! "S3Fast"))

(define copies '("A" "B" "C"))

(define tree-t `(tcon ,(me "Tree")))
(define tree `(lifted ,tree-t))

;; data Tree = Node Int# Tree Tree | Leaf Int# Int# | Empty
(define tree-decl
  (data (me "Tree") '()
        (list (con (me "Node") 1 tree-t `((,int-u int) (,tree-t lifted) (,tree-t lifted)))
              (con (me "Leaf") 2 tree-t `((,int-u int) (,int-u int)))
              (con (me "Empty") 3 tree-t '()))))

;; The visited tiles of knights (tileIndex values, 1..64).
(define visited '(1 11 18 28 35 45 52 62 7 21))

;; case n of { 0# -> done; DEFAULT -> step }
(define (count-down done step)
  `(case* n int (default ,step) (int 0 ,done)))

;;; knights

;; One move from (x, y) by dx, dy with the ops add-x, add-y (+# or
;; -#): canMoveTo, then notElem of its tileIndex (1 or 0). With
;; arith?, the tileIndex itself.
(define (move-int arith? add-x dx add-y dy)
  `(let ((x2 int (prim ,add-x x ,dx)) (y2 int (prim ,add-y y ,dy)))
     (if (prim ">=#" x2 1)
         (if (prim "<=#" x2 s)
             (if (prim ">=#" y2 1)
                 (if (prim "<=#" y2 s)
                     ,(let ([tile '(prim "+#" (prim "*#" (prim "-#" x2 1) s) y2)])
                        (if arith? tile `(call "notElemI" ,tile (gv "visited"))))
                     0)
                 0)
             0)
         0)))

;; move UL (x,y) = (x-1,y-2) ... move RD (x,y) = (x+2,y+1)
(define moves
  '(("-#" 1 "-#" 2) ("+#" 1 "-#" 2) ("-#" 1 "+#" 2) ("+#" 1 "+#" 2)
    ("-#" 2 "-#" 1) ("-#" 2 "+#" 1) ("+#" 2 "-#" 1) ("+#" 2 "+#" 1)))

(define move-names '(k1 k2 k3 k4 k5 k6 k7 k8))

;; k1 + ... + k8
(define (sum-moves add)
  (fold-left (lambda (acc k) `(prim ,add ,acc ,k)) (car move-names) (cdr move-names)))

(define (knights arith? copy)
  (let ([self (string-append (if arith? "knightsArith" "knights") copy)])
    (deftop! self '((n int) (i int) (arr ba) (mask int) (s int) (acc int)) 'int
      (count-down 'acc
        `(let ((t int (prim "indexIntArray#" arr (prim "andI#" i mask)))
               ;; divInt# t s and modInt# t s, GHC's bodies (they
               ;; share yn, c0, c1 as GHC's CSE would)
               (yn int (prim "<#" s 0))
               (c0 int (prim "andI#" (prim "<#" t 0) (prim "notI#" yn)))
               (c1 int (prim "andI#" (prim ">#" t 0) yn))
               (q int (prim "-#" (prim "quotInt#" (prim "+#" t (prim "-#" c0 c1)) s)
                            (prim "orI#" c0 c1)))
               (r int (prim "remInt#" t s))
               (sm int (prim "-#" 0 (prim "andI#" (prim "orI#" c0 c1) (prim "/=#" r 0))))
               (m int (prim "+#" r (prim "andI#" sm s)))
               ;; indexTile, 1-based: x = t div s + 1, y = t mod s + 1
               (x int (prim "+#" q 1))
               (y int (prim "+#" m 1))
               ,@(map (lambda (k mv) `(,k int ,(apply move-int arith? mv)))
                      move-names moves))
           (call ,self (prim "-#" n 1) (prim "+#" i 1) arr mask s
                 (prim "+#" acc ,(sum-moves "+#"))))))))

;; notElemI x xs: 1 if x is not in xs, else 0.
(define not-elem
  (deftop! "notElemI" '((x int) (xs ilist)) 'int
    `(case* xs ilist
       (con ,(types-name "[]") () 1)
       (con ,(types-name ":") ((y boxed) (ys ilist))
            (case* y boxed
              (con ,(types-name "I#") ((v int))
                   (if (prim "==#" x v) 0 (call "notElemI" x ys))))))))

;;; knightsW: the same in Word#. A move by -1 or -2 is minusWord#: at
;;; the edge it wraps to near 2^64, and geWord# 1 then leWord# s
;;; rejects it.

(define (move-word add-x dx add-y dy)
  `(let ((x2 word (prim ,add-x x (lit word ,dx)))
         (y2 word (prim ,add-y y (lit word ,dy))))
     (if (prim "geWord#" x2 (lit word 1))
         (if (prim "leWord#" x2 s)
             (if (prim "geWord#" y2 (lit word 1))
                 (if (prim "leWord#" y2 s)
                     (call "notElemI"
                           (prim "word2Int#"
                                 (prim "plusWord#"
                                       (prim "timesWord#"
                                             (prim "minusWord#" x2 (lit word 1)) s)
                                       y2))
                           (gv "visited"))
                     0)
                 0)
             0)
         0)))

(define word-moves
  (map (lambda (m)
         (list (if (string=? (car m) "+#") "plusWord#" "minusWord#") (cadr m)
               (if (string=? (caddr m) "+#") "plusWord#" "minusWord#") (cadddr m)))
       moves))

(define (knights-w copy)
  (let ([self (string-append "knightsW" copy)])
    (deftop! self '((n int) (i int) (arr ba) (mask int) (s word) (acc int)) 'int
      (count-down 'acc
        `(let ((t word (prim "indexWordArray#" arr (prim "andI#" i mask)))
               (x word (prim "plusWord#" (prim "quotWord#" t s) (lit word 1)))
               (y word (prim "plusWord#" (prim "remWord#" t s) (lit word 1)))
               ,@(map (lambda (k mv) `(,k int ,(apply move-word mv)))
                      move-names word-moves))
           (call ,self (prim "-#" n 1) (prim "+#" i 1) arr mask s
                 (prim "+#" acc ,(sum-moves "+#"))))))))

;;; treejoin

;; lookupT k t: the value of key k in t, or 0.
(define lookup-t
  (deftop! "lookupT" `((k int) (t ,tree)) 'int
    `(case* t ,tree
       (con ,(me "Node") ((k2 int) (l ,tree) (r ,tree))
            (if (prim "<=#" k k2) (call "lookupT" k l) (call "lookupT" k r)))
       (con ,(me "Leaf") ((k2 int) (v int)) (if (prim "==#" k k2) v 0))
       (con ,(me "Empty") () 0))))

;; insertT k e t, as treejoin's (strict: the new subtree is built
;; before its node). An equal key replaces the leaf (treejoin raises).
(define insert-t
  (deftop! "insertT" `((k int) (e int) (t ,tree)) tree
    `(case* t ,tree
       (con ,(me "Node") ((k2 int) (l ,tree) (r ,tree))
            (if (prim "<=#" k k2)
                (let ((l2 ,tree (call "insertT" k e l))) (con-app ,(me "Node") k2 l2 r))
                (let ((r2 ,tree (call "insertT" k e r))) (con-app ,(me "Node") k2 l r2))))
       (con ,(me "Leaf") ((k2 int) (v int))
            (if (prim "<#" k k2)
                (con-app ,(me "Node") k (con-app ,(me "Leaf") k e) t)
                (if (prim ">#" k k2)
                    (con-app ,(me "Node") k2 t (con-app ,(me "Leaf") k e))
                    (con-app ,(me "Leaf") k e))))
       (con ,(me "Empty") () (con-app ,(me "Leaf") k e)))))

;; tjBuild arr j cnt t: inserts key arr[j] with value j, for j up to
;; cnt - 1.
(define tj-build
  (deftop! "tjBuild" `((arr ba) (j int) (cnt int) (t ,tree)) tree
    `(if (prim "==#" j cnt)
         t
         (let ((t2 ,tree (call "insertT" (prim "indexIntArray#" arr j) j t)))
           (call "tjBuild" arr (prim "+#" j 1) cnt t2)))))

;; tjNew arr cnt = tjBuild arr 0 cnt Empty. Called by bench.ss,
;; untimed.
(define tj-new
  (deftop! "tjNew" '((arr ba) (cnt int)) tree
    `(call "tjBuild" arr 0 cnt (con-app ,(me "Empty")))))

(define (tj-lookup copy)
  (let ([self (string-append "tjLookup" copy)])
    (deftop! self `((n int) (i int) (arr ba) (mask int) (t ,tree) (acc int)) 'int
      (count-down 'acc
        `(let ((v int (call "lookupT"
                            (prim "indexIntArray#" arr (prim "andI#" i mask)) t)))
           (call ,self (prim "-#" n 1) (prim "+#" i 1) arr mask t (prim "+#" acc v)))))))

;; insRound arr j end b mask t: inserts arr[j & mask] with value j - b
;; for j up to end - 1.
(define ins-round
  (deftop! "insRound" `((arr ba) (j int) (end int) (b int) (mask int) (t ,tree)) tree
    `(if (prim "==#" j end)
         t
         (let ((t2 ,tree (call "insertT" (prim "indexIntArray#" arr (prim "andI#" j mask))
                               (prim "-#" j b) t)))
           (call "insRound" arr (prim "+#" j 1) end b mask t2)))))

;; walk t p: the sum over the leaves of value xor path code. The path
;; code of the root is 0, a left child 2p + 1, a right one 2p + 2,
;; kept to 20 bits.
(define walk
  (deftop! "walk" `((t ,tree) (p int)) 'int
    `(case* t ,tree
       (con ,(me "Node") ((k2 int) (l ,tree) (r ,tree))
            (prim "+#"
                  (call "walk" l (prim "andI#" (prim "+#" (prim "*#" p 2) 1) 1048575))
                  (call "walk" r (prim "andI#" (prim "+#" (prim "*#" p 2) 2) 1048575))))
       (con ,(me "Leaf") ((k2 int) (v int)) (prim "xorI#" v p))
       (con ,(me "Empty") () 0))))

;; n rounds of 256 inserts, from index b on.
(define (tj-ins copy)
  (let ([self (string-append "tjIns" copy)])
    (deftop! self '((n int) (b int) (arr ba) (mask int) (acc int)) 'int
      (count-down 'acc
        `(let ((t ,tree (call "insRound" arr b (prim "+#" b 256) b mask
                              (con-app ,(me "Empty"))))
               (w int (call "walk" t 0)))
           (call ,self (prim "-#" n 1) (prim "+#" b 256) arr mask (prim "+#" acc w)))))))

`((vhc-core 2)
  (header "main" "S3Fast" (flags 1 () ()) () () #t)
  ,tree-decl
  ,@(sorted-extids
     (append (ghc-extids '("I#" ":" "[]"))
             (op-extids '("+#" "-#" "*#" "quotInt#" "remInt#" "andI#" "orI#" "xorI#"
                          "notI#" "==#" "/=#" "<#" "<=#" ">#" ">=#" "plusWord#"
                          "minusWord#" "timesWord#" "quotWord#" "remWord#" "geWord#"
                          "leWord#" "word2Int#" "indexIntArray#" "indexWordArray#"))))
  ,@(sorted-extdecls (append ghc-extdecls (map (lambda (d) `(extdecl ,d)) s3-prim-decls)))
  ,(top-bind (me "visited") (list-t int-t) (list-of int-t (map boxed visited)))
  ,not-elem
  ,lookup-t
  ,insert-t
  ,tj-build
  ,tj-new
  ,ins-round
  ,walk
  ,@(map (lambda (c) (knights #f c)) copies)
  ,@(map (lambda (c) (knights #t c)) copies)
  ,@(map knights-w copies)
  ,@(map tj-lookup copies)
  ,@(map tj-ins copies))
