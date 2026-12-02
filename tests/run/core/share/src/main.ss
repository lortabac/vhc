;;; The source of tests/run/core/share/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Main of the share program: Lib's bump
;;; counts how often a thunk runs. A let-bound thunk used twice runs
;;; once, two thunks run twice, and a CAF runs once over two NAMEs. A
;;; pap of addI shares its arg, and making it runs nothing. A call
;;; through an alias of a CAF runs the CAF once.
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
     (append
      (ghc-extids '("I#"))
      (list (worker-extid (lib "P") (arrs int-t int-t p-t))
            (vanilla-extid (lib "theCell") cell-t)
            (vanilla-extid (lib "bump") (arr cell-t int-t))
            (vanilla-extid (lib "count") (arr cell-t int-t))
            (vanilla-extid (lib "addI") (arrs int-t int-t int-t))
            (vanilla-extid (lib "aliasF") (arr int-t int-t))
            (vanilla-extid (lib "useAF") (arr int-t int-t)))))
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
  ;; papShared = let h = addI (bump theCell) in P (h 0) (h 100): one
  ;; bump for both fields
  ,(top-bind (me "papShared") p-t
     (let-in (id "h" 0 (arr int-t int-t) 'lifted) (app (gvar (lib "addI")) bump)
       (p (app (loc "h" 0) (boxed 0)) (app (loc "h" 0) (boxed 100)))))
  ;; papLazy = let h = addI (bump theCell) in 7: no bump
  ,(top-bind (me "papLazy") int-t
     (let-in (id "h" 0 (arr int-t int-t) 'lifted) (app (gvar (lib "addI")) bump)
       (boxed 7)))
  ;; aliasShared = P (useAF 1) (useAF 2): useAF calls through the alias
  ;; aliasF to the CAF fcaf, which bumps once for both
  ,(top-bind (me "aliasShared") p-t
     (p (app (gvar (lib "useAF")) (boxed 1)) (app (gvar (lib "useAF")) (boxed 2))))
  ;; crossAlias = aliasF 3: from another module, aliasF is a caf
  ,(top-bind (me "crossAlias") int-t (app (gvar (lib "aliasF")) (boxed 3)))
  ,(top-bind (me "total") int-t (app (gvar (lib "count")) (gvar (lib "theCell")))))
