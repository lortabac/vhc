;;; The source of tests/codegen/foreign.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; Foreign calls, primcalls and primop stubs (S04.T05):
;;; tests/unit/codegen.ss compiles it, loads it and calls the tops.

(define (prim-name occ) `(e "ghc-internal" "GHC.Internal.Prim" ,occ))
(define (types-name occ) `(e "ghc-internal" "GHC.Internal.Types" ,occ))
(define (prim occ) `(var ,(prim-name occ)))
(define (ptype occ) `(tcon ,(prim-name occ)))
(define int-t (ptype "Int#"))
(define word32-t (ptype "Word32#"))
(define word64-t (ptype "Word64#"))
(define double-t (ptype "Double#"))
(define addr-t (ptype "Addr#"))
(define char-t (ptype "Char#"))
(define rw-t (ptype "RealWorld"))
(define state-t `(tcon ,(prim-name "State#") ,rw-t))
(define mba-t `(tcon ,(prim-name "MutableByteArray#") ,rw-t))
(define (arr a b) `(arrow tt many ,a ,b))
(define (arrs . ts) (if (null? (cdr ts)) (car ts) (arr (car ts) (apply arrs (cdr ts)))))
(define (rr occ) `(tprom ,(types-name occ)))
(define zero-rr
  `(tprom ,(types-name "TupleRep")
          (tprom ,(types-name "[]") (tcon ,(types-name "RuntimeRep")))))
;; (# State# RealWorld, t #), t of RuntimeRep rep.
(define (st-t rep t) `(tcon ,(types-name "Tuple2#") ,zero-rr ,rep ,state-t ,t))
;; (# State# RealWorld #)
(define solo-st-t `(tcon ,(types-name "Solo#") ,zero-rr ,state-t))
(define unit-t `(tcon ,(types-name "Unit#")))
(define (me occ) `(e "main" "Ccall" ,occ))
(define (loc occ n) `(var (l ,occ ,n)))
(define (id occ n ty rep) `(id (l ,occ ,n) ,ty ,rep #f))
(define (state-id occ n) (id occ n state-t 'zero))
(define (int n) `(lit (num int ,n)))
(define (top-id occ ty) `(id ,(me occ) ,ty lifted #f))
;; A static fcall of label with conv and safety, of type ty.
(define (fcall conv safety label ty) `(fcall ,conv ,safety (static ,label #t) #f ,ty))
;; A dynamic ccall with safety, of type ty: its first arg is the address.
(define (dyn-fcall safety ty) `(fcall ccall ,safety dynamic #f ,ty))
;; The type of a dynamic labs: Addr# -> Int# -> State# -> (# State#, Int# #).
(define dyn-labs-t (arrs addr-t int-t state-t (st-t (rr "IntRep") int-t)))
(define (fun-label name) `(lit (label ,name isfunction)))
;; d -> T for the type var d of a primop's forall.
(define d-var `(tv (l "d" 0)))
(define type-lifted
  `(tcon ,(prim-name "TYPE")
         (tprom ,(types-name "BoxedRep") (tprom ,(types-name "Lifted")))))
(define (forall-d ty) `(forall (tybndr (l "d" 0) ,type-lifted) specified ,ty))
(define (d-state) `(tcon ,(prim-name "State#") ,d-var))
(define (d-mba) `(tcon ,(prim-name "MutableByteArray#") ,d-var))
;; The type of strlen, labs and friends: a -> State# -> (# State#, r #).
(define (io-t a rep r) (arrs a state-t (st-t rep r)))
;; case e of b { DEFAULT -> rhs }, b a State# token.
(define (after e b n ty rhs) `(case ,e ,(state-id b n) ,ty ((alt default () ,rhs))))
;; writeCharArray# @RealWorld mba i c s
(define (write-char i c s)
  `(app ,(prim "writeCharArray#") (tyarg ,rw-t) ,(loc "mba" 0) ,(int i) (lit (char ,c))
        ,s))
;; readCharArray# @RealWorld mba i s
(define (read-char i s)
  `(app ,(prim "readCharArray#") (tyarg ,rw-t) ,(loc "mba" 0) ,(int i) ,s))
(define sc-t (st-t (rr "WordRep") char-t))
(define si-t (st-t (rr "IntRep") int-t))
;; (# s, x #) of a State# and an Int#.
(define (si s x)
  `(app (var ,(types-name "(#,#)")) (tyarg ,zero-rr) (tyarg ,(rr "IntRep"))
        (tyarg ,state-t) (tyarg ,int-t) ,s ,x))
;; case e of w { (# s, c #) -> rhs } on a (# State#, Char# #).
(define (sc-case e w s c rhs ty)
  `(case ,e ,(id "w" w sc-t '(tuple zero word)) ,ty
     ((alt (acon ,(types-name "(#,#)"))
           (,(state-id "s" s) ,(id "c" c char-t 'word))
           ,rhs))))
(define (int-op occ) `(extid ,(prim-name occ) ,(arrs int-t int-t int-t) lifted primop))

`((vhc-core 2)
  (header "main" "Ccall" (flags 1 () ()) () () #t)
  ,(int-op "*#")
  ,(int-op "+#")
  (extid ,(prim-name "closureSize#") ,(forall-d (arr d-var int-t)) lifted primop)
  (extid ,(prim-name "ord#") ,(arrs char-t int-t) lifted primop)
  (extid ,(prim-name "readCharArray#")
    ,(forall-d (arrs (d-mba) int-t (d-state)
                     `(tcon ,(types-name "Tuple2#") ,zero-rr ,(rr "WordRep") ,(d-state)
                            ,char-t)))
    lifted primop)
  (extid ,(prim-name "writeCharArray#")
    ,(forall-d (arrs (d-mba) int-t char-t (d-state) (d-state)))
    lifted primop)
  (extid
    (e "ghc-internal" "GHC.Internal.Types" "(#,#)")
    (forall
      (tybndr (l "k0" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
      specified
      (forall
        (tybndr (l "k1" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
        specified
        (forall
          (tybndr
            (l "a" 2)
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k0" 0))))
          specified
          (forall
            (tybndr
              (l "b" 3)
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k1" 1))))
            specified
            (arrow tt one
              (tv (l "a" 2))
              (arrow tt one
                (tv (l "b" 3))
                (tcon
                  (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
                  (tv (l "k0" 0))
                  (tv (l "k1" 1))
                  (tv (l "a" 2))
                  (tv (l "b" 3)))))))))
    lifted
    worker)
  (extdecl
    (data
      (e "ghc-internal" "GHC.Internal.Types" "Levity")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      ((con
         (e "ghc-internal" "GHC.Internal.Types" "Lifted")
         1
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity"))
         (e "ghc-internal" "GHC.Internal.Types" "Lifted")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Unlifted")
         2
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity"))
         (e "ghc-internal" "GHC.Internal.Types" "Unlifted")
         ()
         #f))))
  (extdecl
    (data
      (e "ghc-internal" "GHC.Internal.Types" "List")
      ((tcb
         (tybndr
           (l "a" 0)
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
         anon))
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      ((con
         (e "ghc-internal" "GHC.Internal.Types" "[]")
         1
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tv (l "a" 0)))
         (e "ghc-internal" "GHC.Internal.Types" "[]")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" ":")
         2
         ()
         ()
         ((field one (tv (l "a" 0)) lifted (srcbang unpnone strnone) lazy #f)
          (field one
            (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tv (l "a" 0)))
            lifted
            (srcbang unpnone strnone)
            lazy
            #f))
         (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tv (l "a" 0)))
         (e "ghc-internal" "GHC.Internal.Types" ":")
         ((reparg (tv (l "a" 0)) lifted #f)
          (reparg
            (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tv (l "a" 0)))
            lifted
            #f))
         #f))))
  (extdecl
    (data
      (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      ((con
         (e "ghc-internal" "GHC.Internal.Types" "VecRep")
         1
         ()
         ()
         ((field one
            (tcon (e "ghc-internal" "GHC.Internal.Types" "VecCount"))
            lifted
            (srcbang unpnone strnone)
            lazy
            #f)
          (field one
            (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
            lifted
            (srcbang unpnone strnone)
            lazy
            #f))
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "VecRep")
         ((reparg (tcon (e "ghc-internal" "GHC.Internal.Types" "VecCount")) lifted #f)
          (reparg (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem")) lifted #f))
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
         2
         ()
         ()
         ((field one
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "List")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
            lifted
            (srcbang unpnone strnone)
            lazy
            #f))
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
         ((reparg
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "List")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
            lifted
            #f))
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "SumRep")
         3
         ()
         ()
         ((field one
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "List")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
            lifted
            (srcbang unpnone strnone)
            lazy
            #f))
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "SumRep")
         ((reparg
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "List")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
            lifted
            #f))
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
         4
         ()
         ()
         ((field one
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity"))
            lifted
            (srcbang unpnone strnone)
            lazy
            #f))
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
         ((reparg (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity")) lifted #f))
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "IntRep")
         5
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "IntRep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Int8Rep")
         6
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "Int8Rep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Int16Rep")
         7
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "Int16Rep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Int32Rep")
         8
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "Int32Rep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Int64Rep")
         9
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "Int64Rep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "WordRep")
         10
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "WordRep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Word8Rep")
         11
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "Word8Rep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Word16Rep")
         12
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "Word16Rep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Word32Rep")
         13
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "Word32Rep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Word64Rep")
         14
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "Word64Rep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "AddrRep")
         15
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "AddrRep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "FloatRep")
         16
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "FloatRep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "DoubleRep")
         17
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
         (e "ghc-internal" "GHC.Internal.Types" "DoubleRep")
         ()
         #f))))
  (extdecl
    (data
      (e "ghc-internal" "GHC.Internal.Types" "VecCount")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      ((con
         (e "ghc-internal" "GHC.Internal.Types" "Vec2")
         1
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "VecCount"))
         (e "ghc-internal" "GHC.Internal.Types" "Vec2")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Vec4")
         2
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "VecCount"))
         (e "ghc-internal" "GHC.Internal.Types" "Vec4")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Vec8")
         3
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "VecCount"))
         (e "ghc-internal" "GHC.Internal.Types" "Vec8")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Vec16")
         4
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "VecCount"))
         (e "ghc-internal" "GHC.Internal.Types" "Vec16")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Vec32")
         5
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "VecCount"))
         (e "ghc-internal" "GHC.Internal.Types" "Vec32")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Vec64")
         6
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "VecCount"))
         (e "ghc-internal" "GHC.Internal.Types" "Vec64")
         ()
         #f))))
  (extdecl
    (data
      (e "ghc-internal" "GHC.Internal.Types" "VecElem")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      ((con
         (e "ghc-internal" "GHC.Internal.Types" "Int8ElemRep")
         1
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
         (e "ghc-internal" "GHC.Internal.Types" "Int8ElemRep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Int16ElemRep")
         2
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
         (e "ghc-internal" "GHC.Internal.Types" "Int16ElemRep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Int32ElemRep")
         3
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
         (e "ghc-internal" "GHC.Internal.Types" "Int32ElemRep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Int64ElemRep")
         4
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
         (e "ghc-internal" "GHC.Internal.Types" "Int64ElemRep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Word8ElemRep")
         5
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
         (e "ghc-internal" "GHC.Internal.Types" "Word8ElemRep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Word16ElemRep")
         6
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
         (e "ghc-internal" "GHC.Internal.Types" "Word16ElemRep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Word32ElemRep")
         7
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
         (e "ghc-internal" "GHC.Internal.Types" "Word32ElemRep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "Word64ElemRep")
         8
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
         (e "ghc-internal" "GHC.Internal.Types" "Word64ElemRep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "FloatElemRep")
         9
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
         (e "ghc-internal" "GHC.Internal.Types" "FloatElemRep")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "DoubleElemRep")
         10
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
         (e "ghc-internal" "GHC.Internal.Types" "DoubleElemRep")
         ()
         #f))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Prim" "Addr#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep")))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Prim" "CONSTRAINT")
      ((tcb
         (tybndr (l "a" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
         anon))
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Prim" "Char#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "WordRep")))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Prim" "Double#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep")))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Prim" "Int#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Prim" "MutableByteArray#")
      ((tcb
         (tybndr
           (l "a" 0)
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
         anon))
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted"))))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Prim" "State#")
      ((tcb
         (tybndr
           (l "a" 0)
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
         anon))
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "[]")
            (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      ((tcb
         (tybndr (l "a" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
         anon))
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Prim" "Word#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "WordRep")))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Prim" "Word32#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Word32Rep")))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Prim" "Word64#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Word64Rep")))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Types" "Solo#")
      ((tcb
         (tybndr (l "k" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
         (named specified))
       (tcb
         (tybndr
           (l "a" 1)
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k" 0))))
         anon))
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" ":")
            (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
            (tv (l "k" 0))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "[]")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
      ((tcb
         (tybndr (l "k0" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
         (named specified))
       (tcb
         (tybndr (l "k1" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
         (named specified))
       (tcb
         (tybndr
           (l "a" 2)
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k0" 0))))
         anon)
       (tcb
         (tybndr
           (l "b" 3)
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k1" 1))))
         anon))
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" ":")
            (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
            (tv (l "k0" 0))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" ":")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
              (tv (l "k1" 1))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "[]")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))))))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Types" "Unit#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "[]")
            (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))))))

  ;; clen = \s -> strlen "hello"# s: an addr arg, a word64 result (%f0)
  (nonrec ,(top-id "clen" (arrs state-t (st-t (rr "Word64Rep") word64-t)))
    (lam (,(state-id "s" 0))
      (app ,(fcall 'ccall 'unsafe "strlen" (io-t addr-t (rr "Word64Rep") word64-t))
        (lit (string #vu8(104 101 108 108 111)))
        ,(loc "s" 0))))

  ;; cabs1 = \x s -> labs x s, unsafe (%f1)
  (nonrec ,(top-id "cabs1" (io-t int-t (rr "IntRep") int-t))
    (lam (,(id "x" 0 int-t 'int) ,(state-id "s" 1))
      (app ,(fcall 'ccall 'unsafe "labs" (io-t int-t (rr "IntRep") int-t))
        ,(loc "x" 0) ,(loc "s" 1))))

  ;; cabs2 = \x s -> labs x s, safe: the same signature, so %f1 again
  (nonrec ,(top-id "cabs2" (io-t int-t (rr "IntRep") int-t))
    (lam (,(id "x" 0 int-t 'int) ,(state-id "s" 1))
      (app ,(fcall 'ccall 'safe "labs" (io-t int-t (rr "IntRep") int-t))
        ,(loc "x" 0) ,(loc "s" 1))))

  ;; cvoid = \w s -> srand w s: a void result, (# State# #) (%f2)
  (nonrec ,(top-id "cvoid" (arrs word32-t state-t solo-st-t))
    (lam (,(id "w" 0 word32-t 'word32) ,(state-id "s" 1))
      (app ,(fcall 'ccall 'unsafe "srand" (arrs word32-t state-t solo-st-t))
        ,(loc "w" 0) ,(loc "s" 1))))

  ;; cmiss = \x s -> vhc_no_such_symbol x s: loads, raises when called (%f3)
  (nonrec ,(top-id "cmiss" (io-t int-t (rr "IntRep") int-t))
    (lam (,(id "x" 0 int-t 'int) ,(state-id "s" 1))
      (app ,(fcall 'ccall 'unsafe "vhc_no_such_symbol" (io-t int-t (rr "IntRep") int-t))
        ,(loc "x" 0) ,(loc "s" 1))))

  ;; csin = \ds -> sin ds: under-applied, an eta fun as GHC's $wccall (%f4)
  (nonrec ,(top-id "csin" (io-t double-t (rr "DoubleRep") double-t))
    (lam (,(id "ds" 0 double-t 'double))
      (app ,(fcall 'ccall 'unsafe "sin" (io-t double-t (rr "DoubleRep") double-t))
        ,(loc "ds" 0))))

  ;; dynLabs = \x s -> labs through a dynamic call of &labs, unsafe (%d0)
  (nonrec ,(top-id "dynLabs" (io-t int-t (rr "IntRep") int-t))
    (lam (,(id "x" 0 int-t 'int) ,(state-id "s" 1))
      (app ,(dyn-fcall 'unsafe dyn-labs-t) ,(fun-label "labs") ,(loc "x" 0)
           ,(loc "s" 1))))

  ;; dynLabsS = dynLabs, safe: the safety counts, so %d1
  (nonrec ,(top-id "dynLabsS" (io-t int-t (rr "IntRep") int-t))
    (lam (,(id "x" 0 int-t 'int) ,(state-id "s" 1))
      (app ,(dyn-fcall 'safe dyn-labs-t) ,(fun-label "labs") ,(loc "x" 0)
           ,(loc "s" 1))))

  ;; dynLlabs = \x s -> llabs, unsafe: another address, the same %d0
  (nonrec ,(top-id "dynLlabs" (io-t int-t (rr "IntRep") int-t))
    (lam (,(id "x" 0 int-t 'int) ,(state-id "s" 1))
      (app ,(dyn-fcall 'unsafe dyn-labs-t) ,(fun-label "llabs") ,(loc "x" 0)
           ,(loc "s" 1))))

  ;; dynLabsI = dynLabs, interruptible: %d2
  (nonrec ,(top-id "dynLabsI" (io-t int-t (rr "IntRep") int-t))
    (lam (,(id "x" 0 int-t 'int) ,(state-id "s" 1))
      (app ,(dyn-fcall 'interruptible dyn-labs-t) ,(fun-label "labs") ,(loc "x" 0)
           ,(loc "s" 1))))

  ;; dynSel = \tv s -> select(0, NULL, NULL, NULL, tv) through &select:
  ;; 5 args after the address (%d3). The int nfds and result as
  ;; Word32#: the module has no Int32# decl.
  (nonrec ,(top-id "dynSel" (io-t addr-t (rr "Word32Rep") word32-t))
    (lam (,(id "tv" 0 addr-t 'addr) ,(state-id "s" 1))
      (app ,(dyn-fcall 'unsafe (arrs addr-t word32-t addr-t addr-t addr-t addr-t state-t
                                     (st-t (rr "Word32Rep") word32-t)))
           ,(fun-label "select") (lit (num word32 0)) (lit nulladdr) (lit nulladdr)
           (lit nulladdr) ,(loc "tv" 0) ,(loc "s" 1))))

  ;; cpanic = \s -> stg_paniczh "boom"# s: a primcall the runtime has
  (nonrec ,(top-id "cpanic" (arrs state-t (st-t zero-rr unit-t)))
    (lam (,(state-id "s" 0))
      (app ,(fcall 'primcall 'safe "stg_paniczh" (io-t addr-t zero-rr unit-t))
        (lit (string #vu8(98 111 111 109)))
        ,(loc "s" 0))))

  ;; cprobe = \x -> stg_vhcProbe x: a primcall the runtime lacks, a stub
  (nonrec ,(top-id "cprobe" (arrs int-t int-t))
    (lam (,(id "x" 0 int-t 'int))
      (app ,(fcall 'primcall 'safe "stg_vhcProbe" (arrs int-t int-t)) ,(loc "x" 0))))

  ;; pmiss = \@a x -> closureSize# @a x: a primop the runtime lacks, a stub
  (nonrec ,(top-id "pmiss" (forall-d (arr d-var int-t)))
    (lam ((tybndr (l "a" 1) ,type-lifted) ,(id "x" 2 '(tv (l "a" 1)) 'lifted))
      (app ,(prim "closureSize#") (tyarg (tv (l "a" 1))) ,(loc "x" 2))))

  ;; order = \mba s -> 'a' at 0, then 'b' at 0, then read 0: 98 if the
  ;; writes ran in order
  (nonrec ,(top-id "order" (arrs mba-t state-t sc-t))
    (lam (,(id "mba" 0 mba-t 'unlifted) ,(state-id "s" 1))
      ,(after (write-char 0 97 (loc "s" 1)) "s" 2 sc-t
              (after (write-char 0 98 (loc "s" 2)) "s" 3 sc-t
                     (read-char 0 (loc "s" 3))))))

  ;; both = \mba s -> 'a' at 0, 'b' at 1, then ord c0 *# 256# +# ord c1:
  ;; neither write was dropped
  (nonrec ,(top-id "both" (arrs mba-t state-t si-t))
    (lam (,(id "mba" 0 mba-t 'unlifted) ,(state-id "s" 1))
      ,(after (write-char 0 97 (loc "s" 1)) "s" 2 si-t
              (after (write-char 1 98 (loc "s" 2)) "s" 3 si-t
                     (sc-case (read-char 0 (loc "s" 3)) 4 5 6
                              (sc-case (read-char 1 (loc "s" 5)) 7 8 9
                                       (si (loc "s" 8)
                                           `(app ,(prim "+#")
                                                 (app ,(prim "*#")
                                                      (app ,(prim "ord#") ,(loc "c" 6))
                                                      ,(int 256))
                                                 (app ,(prim "ord#") ,(loc "c" 9))))
                                       si-t)
                              si-t))))))
