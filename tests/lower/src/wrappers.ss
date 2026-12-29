;;; The source of tests/lower/wrappers.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;;
;;; fwrapper labels: each is a str atom of its wrapper's signature
;;; string (Note [Wrapper signatures] in (vhc backend lower-env)), one
;;; wrapper per kind of token. The boxes are the module's own: the rule
;;; reads the decl, not the name. Only Bool, Char, () and IO go by
;;; name. tests/unit/lower.ss checks the strings, in order.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Wrappers" occ))
(define (rep-t occ) `(tprom ,(types-name occ)))
(define (box-t occ . args) `(tcon ,(me occ) ,@args))
(define (io-t a) `(tcon ,(types-name "IO") ,a))
(define addr-u (prim-t "Addr#"))
(define (label n) (string-append "zdmainzdWrapperszdWrapperszuw" (number->string n)))
;; The type var of the tcb (tcb (tybndr NAME KIND) VIS): (tv NAME).
(define (tcb-tv t)
  (let ([bndr (cadr t)])
    `(tv ,(cadr bndr))))
;; A box decl: data occ tcbs = occ field, field of type ty and rep.
(define (box occ tcbs ty rep)
  (data (me occ) tcbs
        (list (con (me occ) 1 (apply box-t occ (map tcb-tv tcbs))
                   `((,ty ,rep))))))
;; wN = \g -> g &<wrapper N>, g :: Addr# -> Int
(define (wtop n)
  (let ([g-t (arr addr-u int-t)])
    `(nonrec (id ,(me (string-append "w" (number->string n))) ,(arr g-t int-t) lifted #f)
       ,(lam (list (id "g" 0 g-t 'lifted))
             (app (loc "g" 0) `(lit (label ,(label n) isfunction)))))))
(define (fwrapper n ty) `(fwrapper ,(label n) ,ty ccall))
(define i32-t (box-t "I32"))
(define a0 (tv "a" 0))

`((vhc-core 2)
  (header "main" "Wrappers" (flags 1 () ()) () () #t)
  ,(box "Dbl" '() (prim-t "Double#") 'double)
  ,(box "Flt" '() (prim-t "Float#") 'float)
  ;; FunPtr a and StablePtr a are boxes of an addr, as Ptr
  ,(box "FunPtr" (list (tcb "a" 0)) addr-u 'addr)
  ,(box "I32" '() (prim-t "Int32#") 'int32)
  ,(box "Ptr" (list (tcb "a" 0)) addr-u 'addr)
  ,(box "StablePtr" (list (tcb "a" 0)) addr-u 'addr)
  ,(box "W8" '() (prim-t "Word8#") 'word8)
  ,@(sorted-extdecls
     (append ghc-extdecls
             (as-extdecls
              (list `(prim ,(prim-name "Addr#") () ,(prim-t "TYPE" addr-rr))
                    `(prim ,(prim-name "Double#") () ,(prim-t "TYPE" (rep-t "DoubleRep")))
                    `(prim ,(prim-name "Float#") () ,(prim-t "TYPE" (rep-t "FloatRep")))
                    `(prim ,(prim-name "Int32#") () ,(prim-t "TYPE" int32-rr))
                    `(prim ,(prim-name "Word8#") () ,(prim-t "TYPE" (rep-t "Word8Rep")))
                    ;; IO is only named, by the TYPEs
                    `(abstract ,(types-name "IO") (,(tcb "a" 0)) ,type-lifted)))))
  ,@(map wtop (iota 9))
  ;; "io int32 > int32"
  ,(fwrapper 0 (arr i32-t (io-t i32-t)))
  ;; "pure double > double"
  ,(fwrapper 1 (arr (box-t "Dbl") (box-t "Dbl")))
  ;; "io bool > bool"
  ,(fwrapper 2 (arr bool-t (io-t bool-t)))
  ;; "io word32 > word32": Char# is WordRep, but Char is word32
  ,(fwrapper 3 (arr char-t (io-t char-t)))
  ;; "io > void": no arg, an IO () result
  ,(fwrapper 4 (io-t unit-t))
  ;; "io addr addr > int32": the forall goes
  ,(fwrapper 5 (forall "a" 0 type-lifted
                 (arrs (box-t "Ptr" a0) (box-t "Ptr" a0) (io-t i32-t))))
  ;; "io addr addr word8 float int > int"
  ,(fwrapper 6 (forall "a" 0 type-lifted
                 (arrs (box-t "FunPtr" (arr int-t (io-t int-t))) (box-t "StablePtr" a0)
                       (box-t "W8") (box-t "Flt") int-t (io-t int-t))))
  ;; "pure int > void": a pure () result
  ,(fwrapper 7 (arr int-t unit-t))
  ;; the same TYPE as 0: the same string, so the same index
  ,(fwrapper 8 (arr i32-t (io-t i32-t))))
