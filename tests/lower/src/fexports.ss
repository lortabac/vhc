;;; The source of tests/lower/fexports.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;;
;;; Foreign exports: each fexport is an entry of the IR module, its C
;;; signature from its TYPE (Note [Foreign exports] in (vhc backend
;;; lower)). One export per kind of token, and every rep token. The
;;; boxes are the module's own: the rule reads the decl, not the name.
;;; Only Bool, Char, () and IO go by name. f5 is bound in a rec, and
;;; f9's export is capi (the same as ccall). tests/unit/lower.ss
;;; checks the entries; tests/unit/capi.ss compares the stub with
;;; tests/codegen/Fexports.capi.c.golden.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Fexports" occ))

(define (rep-t occ) `(tprom ,(types-name occ)))

(define (box-t occ . args) `(tcon ,(me occ) ,@args))

(define (io-t a) `(tcon ,(types-name "IO") ,a))

(define addr-u (prim-t "Addr#"))

;; The type var of the tcb (tcb (tybndr NAME KIND) VIS): (tv NAME).
(define (tcb-tv t)
  (let ([bndr (cadr t)])
    `(tv ,(cadr bndr))))

;; A box decl: data occ tcbs = occ field, field of type ty and rep.
(define (box occ tcbs ty rep)
  (data (me occ) tcbs
        (list (con (me occ) 1 (apply box-t occ (map tcb-tv tcbs))
                   `((,ty ,rep))))))

;; A prim of kind TYPE rr.
(define (prim-of occ rr) `(prim ,(prim-name occ) () ,(prim-t "TYPE" (rep-t rr))))

(define (f-name n) (me (string-append "f" (number->string n))))

;; fN = \x -> x, of Int -> Int: the binder of export N. The TYPE of an
;; export is not its binder's. f5 is a rec of one def.
(define (ftop n)
  (let ([bndr `(id ,(f-name n) ,(arr int-t int-t) lifted #f)]
        [rhs (lam (list (id "x" 0 int-t 'lifted)) (loc "x" 0))])
    (if (= n 5)
        `(rec (def ,bndr ,rhs))
        `(nonrec ,bndr ,rhs))))

(define (fexport n cname ty)
  `(fexport ,(f-name n) ,ty ,cname ,(if (= n 9) 'capi 'ccall)))

(define a0 (tv "a" 0))

`((vhc-core 2)
  (header "main" "Fexports" (flags 1 () ()) () () #t)
  ,(box "Dbl" '() (prim-t "Double#") 'double)
  ,(box "Flt" '() (prim-t "Float#") 'float)
  ;; FunPtr a and StablePtr a are boxes of an addr, as Ptr
  ,(box "FunPtr" (list (tcb "a" 0)) addr-u 'addr)
  ,(box "I16" '() (prim-t "Int16#") 'int16)
  ,(box "I32" '() (prim-t "Int32#") 'int32)
  ,(box "I64" '() (prim-t "Int64#") 'int64)
  ,(box "I8" '() (prim-t "Int8#") 'int8)
  ,(box "Ptr" (list (tcb "a" 0)) addr-u 'addr)
  ,(box "StablePtr" (list (tcb "a" 0)) addr-u 'addr)
  ,(box "W" '() (prim-t "Word#") 'word)
  ,(box "W16" '() (prim-t "Word16#") 'word16)
  ,(box "W32" '() (prim-t "Word32#") 'word32)
  ,(box "W64" '() (prim-t "Word64#") 'word64)
  ,(box "W8" '() (prim-t "Word8#") 'word8)
  ,@(sorted-extdecls
     (append ghc-extdecls
             (as-extdecls
              (list (prim-of "Addr#" "AddrRep")
                    (prim-of "Double#" "DoubleRep")
                    (prim-of "Float#" "FloatRep")
                    (prim-of "Int8#" "Int8Rep")
                    (prim-of "Int16#" "Int16Rep")
                    (prim-of "Int32#" "Int32Rep")
                    (prim-of "Int64#" "Int64Rep")
                    (prim-of "Word#" "WordRep")
                    (prim-of "Word8#" "Word8Rep")
                    (prim-of "Word16#" "Word16Rep")
                    (prim-of "Word32#" "Word32Rep")
                    (prim-of "Word64#" "Word64Rep")
                    ;; IO is only named, by the TYPEs
                    `(abstract ,(types-name "IO") (,(tcb "a" 0)) ,type-lifted)))))
  ,@(map ftop (iota 10))
  ;; io (int32) > int32
  ,(fexport 0 "fx_i32" (arr (box-t "I32") (io-t (box-t "I32"))))
  ;; pure (double) > double
  ,(fexport 1 "fx_dbl" (arr (box-t "Dbl") (box-t "Dbl")))
  ;; io (bool) > bool
  ,(fexport 2 "fx_bool" (arr bool-t (io-t bool-t)))
  ;; io (word32) > word32: Char# is WordRep, but Char is word32
  ,(fexport 3 "fx_char" (arr char-t (io-t char-t)))
  ;; io () > void: no arg, an IO () result
  ,(fexport 4 "fx_unit" (io-t unit-t))
  ;; io (addr addr) > int32: the forall goes
  ,(fexport 5 "fx_ptrs" (forall "a" 0 type-lifted
                          (arrs (box-t "Ptr" a0) (box-t "Ptr" a0) (io-t (box-t "I32")))))
  ;; io (addr addr word8 float int) > int
  ,(fexport 6 "fx_mixed" (forall "a" 0 type-lifted
                           (arrs (box-t "FunPtr" (arr int-t (io-t int-t)))
                                 (box-t "StablePtr" a0) (box-t "W8") (box-t "Flt") int-t
                                 (io-t int-t))))
  ;; pure (int) > void: a pure () result
  ,(fexport 7 "fx_pure_unit" (arr int-t unit-t))
  ;; io (int8 int16 int64 word word16 word32 word64) > word64: the
  ;; other rep tokens
  ,(fexport 8 "fx_ints" (arrs (box-t "I8") (box-t "I16") (box-t "I64") (box-t "W")
                              (box-t "W16") (box-t "W32") (box-t "W64")
                              (io-t (box-t "W64"))))
  ;; pure () > int: a value, no args
  ,(fexport 9 "fx_const" int-t))
