;;; The source of tests/run/core/heads/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Main of the heads program: Lib's shapes
;;; applied. caseLazy's arg divides by zero if forced: it must not be.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))
(define (lib occ) (main-name "Lib" occ))
(define shape-t (arrs bool-t int-t int-t))
(define shapes '("caseCase" "caseUnl" "caseTup" "caseLazy" "castCase" "letHead" "letArg"
                 "lamHead" "letUnl"))
(define (call occ b n) (app (gvar (lib occ)) b (boxed n)))

`((vhc-core 2)
  (header "main" "Main" (flags 1 () ()) ((dep "main" "Lib")) () #t)
  ,@(sorted-extids
     (append
      (ghc-extids '("I#" "False" "True"))
      (map (lambda (occ) (vanilla-extid (lib occ) shape-t)) shapes)))
  ,@ghc-extdecls
  ;; caseCase True 5 = inc (dbl 5); caseCase False 5 = sinkL (inc 5)
  ,(top-bind (me "veritasT") int-t (call "caseCase" true 5))
  ,(top-bind (me "veritasF") int-t (call "caseCase" false 5))
  ,(top-bind (me "unl") int-t (call "caseUnl" true 7))
  ,(top-bind (me "tup") int-t (call "caseTup" true 3))
  ,(top-bind (me "lazy") int-t (call "caseLazy" true 4))
  ,(top-bind (me "cast") int-t (call "castCase" true 9))
  ,(top-bind (me "letHead") int-t (call "letHead" true 4))
  ,(top-bind (me "letArg") int-t (call "letArg" true 4))
  ,(top-bind (me "lamHead") int-t (call "lamHead" true 4))
  ,(top-bind (me "letUnl") int-t (call "letUnl" true 4)))
