;;; The source of tests/run/core/share/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Main of the share program: Lib's bump
;;; counts how often a thunk runs. A let-bound thunk used twice runs
;;; once, two thunks run twice, and a CAF runs once over two NAMEs.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))
(define (lib occ) (main-name "Lib" occ))
(define cell-t `(tcon ,(lib "Cell")))
(define p-t `(tcon ,(lib "P")))
(define bump (app (gvar (lib "bump")) (gvar (lib "theCell"))))
(define (p a b) (app (gvar (lib "P")) a b))

`((vhc-core 2)
  (header "main" "Main" (flags 1 () ()) ((dep "main" "Lib")) () #t)
  ,@(sorted-extids
     (list (worker-extid (lib "P") (arrs int-t int-t p-t))
           (vanilla-extid (lib "theCell") cell-t)
           (vanilla-extid (lib "bump") (arr cell-t int-t))
           (vanilla-extid (lib "count") (arr cell-t int-t))))
  ,@(sorted-extdecls
     (append
      ghc-extdecls
      (list
        `(extdecl ,(data (lib "Cell") '()
                        (list (con (lib "Cell") 1 cell-t `((,mba-t unlifted))))))
        `(extdecl ,(data (lib "P") '()
                        (list (con (lib "P") 1 p-t `((,int-t lifted) (,int-t lifted)))))))))
  ;; shared = let t = bump theCell in P t t
  ,(top-bind (me "shared") p-t
     (let-in (id "t" 0 int-t 'lifted) bump (p (loc "t" 0) (loc "t" 0))))
  ;; unshared = P (bump theCell) (bump theCell)
  ,(top-bind (me "unshared") p-t (p bump bump))
  ;; once = bump theCell: a CAF
  ,(top-bind (me "once") int-t bump)
  ,(top-bind (me "viaCaf") p-t (p (gvar (me "once")) (gvar (me "once"))))
  ,(top-bind (me "total") int-t (app (gvar (lib "count")) (gvar (lib "theCell")))))
