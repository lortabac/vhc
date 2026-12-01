;;; The source of tests/run/core/enums/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Main of the enums program: Lib's enum and
;;; Bool functions, a case on a Bool, and the class Cycle used through
;;; its instances.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))
(define (lib occ) (main-name "Lib" occ))
(define color-t `(tcon ,(lib "Color")))
(define (cycle-t a) `(tcon ,(lib "Cycle") ,a))
(define (color occ) (gvar (lib occ)))
(define (call occ . args) (apply app (gvar (lib occ)) args))
(define poly-t
  (forall "a" 0 type-lifted
    `(arrow ct many ,(cycle-t (tv "a" 0)) ,(arr (tv "a" 0) (tv "a" 0)))))
;; raiseDivZero# @Bool (##)
(define boom (app (gvar (prim-name "raiseDivZero#")) (tyarg lifted-rr) (tyarg bool-t)
                  (gvar (types-name "(##)"))))

`((vhc-core 2)
  (header "main" "Main" (flags 1 () ()) ((dep "main" "Lib")) () #t)
  ,@(sorted-extids
     (append
      (ghc-extids '("False" "True" "raiseDivZero#" "(##)" "(,)" ":" "[]"))
      (list (worker-extid (lib "Red") color-t)
            (worker-extid (lib "Green") color-t)
            (worker-extid (lib "Blue") color-t)
            `(extid ,(lib "step") ,poly-t lifted classop)
            (vanilla-extid (lib "next") (arr color-t color-t))
            (vanilla-extid (lib "isRed") (arr color-t bool-t))
            (vanilla-extid (lib "notB") (arr bool-t bool-t))
            (vanilla-extid (lib "andB") (arrs bool-t bool-t bool-t))
            (vanilla-extid (lib "$fCycleColor") (cycle-t color-t))
            (vanilla-extid (lib "$fCycleBool") (cycle-t bool-t))
            (vanilla-extid (lib "twice") poly-t))))
  ,@(sorted-extdecls
     (append
      ghc-extdecls
      (list
        `(extdecl ,(enum-data (lib "Color") lib '("Red" "Green" "Blue")))
        `(extdecl
          (class ,(lib "Cycle") (,(tcb "a" 0)) ,constraint-lifted 0
            (con ,(lib "C:Cycle") 1 () ()
              ((field many ,(arr (tv "a" 0) (tv "a" 0)) lifted (srcbang unpnone strnone)
                      lazy #f))
              ,(cycle-t (tv "a" 0)) ,(lib "C:Cycle")
              ((reparg ,(arr (tv "a" 0) (tv "a" 0)) lifted #f)) #f)
            #t)))))
  ,(top-bind (me "colors") (list-t color-t)
     (list-of color-t (list (color "Red") (call "next" (color "Red"))
                            (call "next" (call "next" (color "Red")))
                            (call "next" (color "Blue")))))
  ,(top-bind (me "reds") (tup2-t bool-t bool-t)
     (tup2 bool-t bool-t (call "isRed" (color "Red")) (call "isRed" (color "Blue"))))
  ,(top-bind (me "notTrue") bool-t (call "notB" true))
  ,(top-bind (me "andLazy") bool-t (call "andB" false boom))
  ,(top-bind (me "andBoom") bool-t (call "andB" true boom))
  ;; pick = case isRed (next Blue) of { False -> Green; True -> Blue }
  ,(top-bind (me "pick") color-t
     (case-of (call "isRed" (call "next" (color "Blue"))) (id "b" 0 bool-t 'lifted) color-t
       (list (alt-con (types-name "False") '() (color "Green"))
             (alt-con (types-name "True") '() (color "Blue")))))
  ,(top-bind (me "stepGreen") color-t
     (app (gvar (lib "step")) (tyarg color-t) (gvar (lib "$fCycleColor")) (color "Green")))
  ,(top-bind (me "twiceRed") color-t
     (call "twice" (tyarg color-t) (gvar (lib "$fCycleColor")) (color "Red")))
  ,(top-bind (me "twiceTrue") bool-t
     (call "twice" (tyarg bool-t) (gvar (lib "$fCycleBool")) true))
  ,(top-bind (me "dict") (cycle-t color-t) (gvar (lib "$fCycleColor"))))
