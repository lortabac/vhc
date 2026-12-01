;;; The source of tests/run/core/calls/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Main of the calls program: partial and
;;; over-applications of Lib's functions, Lib's unboxed pair taken
;;; apart here and in Lib, negative Ints in a box and in a pair, and
;;; Lib's alias tops.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))
(define (lib occ) (main-name "Lib" occ))
(define (call occ . args) (apply app (gvar (lib occ)) args))
(define ii-t (utup2-t lifted-rr lifted-rr int-t int-t))
(define box-t `(tcon ,(lib "Box")))
(define ints3 (arrs int-t int-t int-t int-t))
(define pair-t (tup2-t int-t int-t))

`((vhc-core 2)
  (header "main" "Main" (flags 1 () ()) ((dep "main" "Lib")) () #t)
  ,@(sorted-extids
     (append
      (ghc-extids '("I#" "(#,#)" "(,)"))
      (list (worker-extid (lib "Box") (arr int-t box-t))
            (vanilla-extid (lib "add3") ints3)
            (vanilla-extid (lib "twice") (arrs (arr int-t int-t) int-t int-t))
            (vanilla-extid (lib "idf") (forall "a" 0 type-lifted (arr (tv "a" 0) (tv "a" 0))))
            (vanilla-extid (lib "quotRem2") (arrs int-t int-t ii-t))
            (vanilla-extid (lib "pairQR") (arrs int-t int-t pair-t))
            (vanilla-extid (lib "addB") ints3)
            (vanilla-extid (lib "useAlias") (arr int-t int-t)))))
  ,@(sorted-extdecls
     (append
      ghc-extdecls
      (list
        `(extdecl ,(data (lib "Box") '()
                        (list (con (lib "Box") 1 box-t `((,int-t lifted)))))))))
  ;; pap = add3 1 2: a function, printed unforced
  ,(top-bind (me "pap") (arr int-t int-t) (call "add3" (boxed 1) (boxed 2)))
  ,(top-bind (me "papUse") int-t (call "twice" (call "add3" (boxed 1) (boxed 2)) (boxed 10)))
  ;; over = idf add3 1 2 3: idf takes one arg and gets four
  ,(top-bind (me "over") int-t
     (call "idf" (tyarg ints3) (gvar (lib "add3")) (boxed 1) (boxed 2) (boxed 3)))
  ;; letPap = let p = idf add3 1 in p 2 3: a thunk of a pap, applied
  ,(top-bind (me "letPap") int-t
     (let-in (id "p" 0 (arrs int-t int-t int-t) 'lifted)
             (call "idf" (tyarg ints3) (gvar (lib "add3")) (boxed 1))
       (app (loc "p" 0) (boxed 2) (boxed 3))))
  ;; letPapTwice = let h = add3 1 2 in (h 3, h 4): h is a pap, no thunk
  ,(top-bind (me "letPapTwice") pair-t
     (let-in (id "h" 0 (arr int-t int-t) 'lifted) (call "add3" (boxed 1) (boxed 2))
       (tup2 int-t int-t (app (loc "h" 0) (boxed 3)) (app (loc "h" 0) (boxed 4)))))
  ;; aliasCall = useAlias 2: Lib calls add3 through two alias tops
  ,(top-bind (me "aliasCall") int-t (call "useAlias" (boxed 2)))
  ;; crossAlias = addB 1 2 3: from another module addB is a caf, forced
  ,(top-bind (me "crossAlias") int-t (call "addB" (boxed 1) (boxed 2) (boxed 3)))
  ;; swapped = case quotRem2 17 5 of { (# q, r #) -> (r, q) }
  ,(top-bind (me "swapped") pair-t
     (case-of (call "quotRem2" (boxed 17) (boxed 5)) (id "t" 0 ii-t '(tuple lifted lifted))
              pair-t
       (list (alt-con (types-name "(#,#)")
                      (list (id "q" 1 int-t 'lifted) (id "r" 2 int-t 'lifted))
               (tup2 int-t int-t (loc "r" 2) (loc "q" 1))))))
  ,(top-bind (me "qr") pair-t (call "pairQR" (boxed 17) (boxed 5)))
  ,(top-bind (me "qrNeg") pair-t (call "pairQR" (boxed -17) (boxed 5)))
  ,(top-bind (me "boxNeg") box-t (app (gvar (lib "Box")) (boxed -3))))
