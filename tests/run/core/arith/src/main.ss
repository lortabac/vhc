;;; The source of tests/run/core/arith/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Main of the arith program: CAFs that call
;;; Lib's functions and build Lib's cons, divide by zero, and seq.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))
(define (lib occ) (main-name "Lib" occ))
(define n-t `(tcon ,(lib "N")))
(define pair-t `(tcon ,(lib "Pair")))
(define (n k) (app (gvar (lib "N")) (int k)))
(define (call occ . args) (apply app (gvar (lib occ)) args))
(define (seq a b) (app (gvar (prim-name "seq")) (tyarg lifted-rr) (tyarg n-t) (tyarg n-t) a b))
(define (n-top occ rhs) (top-bind (me occ) n-t rhs))

`((vhc-core 2)
  (header "main" "Main" (flags 1 () ()) ((dep "main" "Lib")) () #t)
  ,@(sorted-extids
     (append
      (ghc-extids '("seq"))
      (list (worker-extid (lib "N") (arr int-u n-t))
            (worker-extid (lib "Pair") (arrs n-t n-t pair-t))
            (vanilla-extid (lib "constN") (arrs n-t n-t n-t))
            (vanilla-extid (lib "divN") (arrs n-t n-t n-t))
            (vanilla-extid (lib "fact") (arr n-t n-t))
            (vanilla-extid (lib "minus") (arrs n-t n-t n-t))
            (vanilla-extid (lib "plus") (arrs n-t n-t n-t))
            (vanilla-extid (lib "times") (arrs n-t n-t n-t)))))
  ,@(sorted-extdecls
     (append
      ghc-extdecls
      (list
        `(extdecl ,(data (lib "N") '() (list (con (lib "N") 1 n-t `((,int-u int))))))
        `(extdecl ,(data (lib "Pair") '()
                        (list (con (lib "Pair") 1 pair-t `((,n-t lifted) (,n-t lifted)))))))))
  ,(n-top "five" (call "plus" (n 2) (n 3)))
  ,(n-top "neg" (call "minus" (n 2) (n 5)))
  ,(n-top "fact10" (call "fact" (n 10)))
  ,(top-bind (me "pair") pair-t (app (gvar (lib "Pair")) (n 1) (call "times" (n 6) (n 7))))
  ,(n-top "quot7" (call "divN" (n 22) (n 3)))
  ,(n-top "divZero" (call "divN" (n 1) (n 0)))
  ,(top-bind (me "pairBoom") pair-t (app (gvar (lib "Pair")) (n 1) (call "divN" (n 1) (n 0))))
  ,(n-top "lazyArg" (call "constN" (n 9) (call "divN" (n 1) (n 0))))
  ,(n-top "seqOk" (seq (n 1) (n 2)))
  ,(n-top "seqBoom" (seq (call "divN" (n 1) (n 0)) (n 2))))
