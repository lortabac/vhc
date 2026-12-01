;;; The source of tests/run/core/enums/lib.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Lib of the enums program: an enum Color,
;;; cases on it and on GHC's Bool, and a unary class Cycle with two
;;; instances.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Lib" occ))
(define color-t `(tcon ,(me "Color")))
(define (cycle-t a) `(tcon ,(me "Cycle") ,a))
(define (c-id occ k) (id occ k color-t 'lifted))
(define (b-id occ k) (id occ k bool-t 'lifted))
(define (color occ) (gvar (me occ)))
;; forall a. Cycle a => a -> a, its tv serial 0
(define poly-t
  (forall "a" 0 type-lifted
    `(arrow ct many ,(cycle-t (tv "a" 0)) ,(arr (tv "a" 0) (tv "a" 0)))))

`((vhc-core 2)
  (header "main" "Lib" (flags 1 () ()) () () #t)
  ;; data Color = Red | Green | Blue
  ,(enum-data (me "Color") me '("Red" "Green" "Blue"))
  ;; class Cycle a where step :: a -> a (unary)
  (class ,(me "Cycle") (,(tcb "a" 0)) ,constraint-lifted 0
    (con ,(me "C:Cycle") 1 () ()
      ((field many ,(arr (tv "a" 0) (tv "a" 0)) lifted (srcbang unpnone strnone) lazy #f))
      ,(cycle-t (tv "a" 0)) ,(me "C:Cycle")
      ((reparg ,(arr (tv "a" 0) (tv "a" 0)) lifted #f)) #f)
    #t)
  ,@(ghc-extids '("False" "True"))
  ,@ghc-extdecls
  (dictsel ,(me "step") ,(me "Cycle") 0)
  ;; step = \@a d -> step @a d: the selector, as GHC exports it
  ,(top-bind (me "step") poly-t
     (lam (list (tybndr "a" 1 type-lifted) (id "d" 2 (cycle-t (tv "a" 1)) 'lifted))
       (app (gvar (me "step")) (tyarg (tv "a" 1)) (loc "d" 2))))
  ;; next = \c -> case c of { Red -> Green; Green -> Blue; Blue -> Red }
  ,(top-bind (me "next") (arr color-t color-t)
     (lam (list (c-id "c" 0))
       (case-of (loc "c" 0) (c-id "c1" 1) color-t
         (list (alt-con (me "Red") '() (color "Green"))
               (alt-con (me "Green") '() (color "Blue"))
               (alt-con (me "Blue") '() (color "Red"))))))
  ;; isRed = \c -> case c of { DEFAULT -> False; Red -> True }
  ,(top-bind (me "isRed") (arr color-t bool-t)
     (lam (list (c-id "c" 0))
       (case-of (loc "c" 0) (c-id "c1" 1) bool-t
         (list (alt-default false) (alt-con (me "Red") '() true)))))
  ;; notB = \b -> case b of { False -> True; True -> False }
  ,(top-bind (me "notB") (arr bool-t bool-t)
     (lam (list (b-id "b" 0))
       (case-of (loc "b" 0) (b-id "b1" 1) bool-t
         (list (alt-con (types-name "False") '() true)
               (alt-con (types-name "True") '() false)))))
  ;; andB = \a b -> case a of { False -> False; True -> b }: b is lazy
  ,(top-bind (me "andB") (arrs bool-t bool-t bool-t)
     (lam (list (b-id "a" 0) (b-id "b" 1))
       (case-of (loc "a" 0) (b-id "a1" 2) bool-t
         (list (alt-con (types-name "False") '() false)
               (alt-con (types-name "True") '() (loc "b" 1))))))
  ;; $fCycleColor = C:Cycle @Color next
  ,(top-bind (me "$fCycleColor") (cycle-t color-t)
     (app (gvar (me "C:Cycle")) (tyarg color-t) (gvar (me "next"))))
  ;; $fCycleBool = C:Cycle @Bool notB
  ,(top-bind (me "$fCycleBool") (cycle-t bool-t)
     (app (gvar (me "C:Cycle")) (tyarg bool-t) (gvar (me "notB"))))
  ;; twice = \@a d x -> step @a d (step @a d x)
  ,(top-bind (me "twice") poly-t
     (lam (list (tybndr "a" 1 type-lifted) (id "d" 2 (cycle-t (tv "a" 1)) 'lifted)
                (id "x" 3 (tv "a" 1) 'lifted))
       (app (gvar (me "step")) (tyarg (tv "a" 1)) (loc "d" 2)
            (app (gvar (me "step")) (tyarg (tv "a" 1)) (loc "d" 2) (loc "x" 3))))))
