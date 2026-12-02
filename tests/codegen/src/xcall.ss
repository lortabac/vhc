;;; The source of tests/codegen/xcall.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; Calls of imported funs (S04.T06c): compiled against the .vbi of
;;; xcalllib.vcore, whose kinds make them calls and paps by atoms.
;;; tests/unit/codegen.ss loads both and calls the tops.

(define (prim-name occ) `(e "ghc-internal" "GHC.Internal.Prim" ,occ))
(define (types-name occ) `(e "ghc-internal" "GHC.Internal.Types" ,occ))
(define (prim occ) `(var ,(prim-name occ)))
(define int-t `(tcon ,(prim-name "Int#")))
(define int-box `(tcon ,(types-name "Int")))
(define state-t `(tcon ,(prim-name "State#") (tcon ,(prim-name "RealWorld"))))
(define unit-t `(tcon ,(types-name "Unit#")))
(define type-lifted
  `(tcon ,(prim-name "TYPE")
         (tprom ,(types-name "BoxedRep") (tprom ,(types-name "Lifted")))))
;; The RuntimeReps of Int#, of a lifted type and of a zero one.
(define int-rr `(tprom ,(types-name "IntRep")))
(define lifted-rr `(tprom ,(types-name "BoxedRep") (tprom ,(types-name "Lifted"))))
(define zero-rr
  `(tprom ,(types-name "TupleRep")
          (tprom ,(types-name "[]") (tcon ,(types-name "RuntimeRep")))))
(define (arr a b) `(arrow tt many ,a ,b))
(define (arrs . ts) (if (null? (cdr ts)) (car ts) (arr (car ts) (apply arrs (cdr ts)))))
(define int-fun (arr int-t int-t))
(define box-fun (arr int-box int-box))
(define (loc occ n) `(var (l ,occ ,n)))
(define (id occ n ty rep) `(id (l ,occ ,n) ,ty ,rep #f))
(define (box-id occ n) (id occ n int-box 'lifted))
(define (int-id occ n) (id occ n int-t 'int))
(define (int n) `(lit (num int ,n)))
(define (boxed e) `(app (var ,(types-name "I#")) ,e))
(define (int-op occ) `(extid ,(prim-name occ) ,(arrs int-t int-t int-t) lifted primop))
(define (op occ a b) `(app ,(prim occ) ,a ,b))
(define (case-of e b ty alts) `(case ,e ,b ,ty ,alts))
(define (alt occ bs rhs) `(alt (acon ,occ) ,bs ,rhs))
(define (default-alt rhs) `(alt default () ,rhs))

;; (# Int#, Int# #), its rep, and its con applied to a and b.
(define ii-t `(tcon ,(types-name "Tuple2#") ,int-rr ,int-rr ,int-t ,int-t))
(define ii-rep '(tuple int int))
(define (ii a b)
  `(app (var ,(types-name "(#,#)")) (tyarg ,int-rr) (tyarg ,int-rr) (tyarg ,int-t)
        (tyarg ,int-t) ,a ,b))
;; (# State# RealWorld, a #), its rep for a lifted a, and its con.
(define (sa-t a) `(tcon ,(types-name "Tuple2#") ,zero-rr ,lifted-rr ,state-t ,a))
(define sa-rep '(tuple zero lifted))
(define (sa a s x)
  `(app (var ,(types-name "(#,#)")) (tyarg ,zero-rr) (tyarg ,lifted-rr) (tyarg ,state-t)
        (tyarg ,a) ,s ,x))

;; IO a = IO (State# RealWorld -> (# State# RealWorld, a #)), and N:IO.
(define tv-a '(tv (l "a" 0)))
(define (io-rep a) (arr state-t (sa-t a)))
(define (io-t a) `(tcon ,(types-name "IO") ,a))
(define io-decl
  `(extdecl
     (newtype ,(types-name "IO") ((tcb (tybndr (l "a" 0) ,type-lifted) anon)) ,type-lifted
       (con ,(types-name "IO") 1 () ()
         ((field one ,(io-rep tv-a) lifted (srcbang unpnone strnone) lazy #f))
         ,(io-t tv-a) ,(types-name "IO") ((reparg ,(io-rep tv-a) lifted #f)) #f)
       ,(types-name "N:IO"))))
(define io-axiom
  `(extdecl
     (axiom ,(types-name "N:IO") representational ,(types-name "IO")
       ((branch ((tybndr (l "a" 0) ,type-lifted)) () () (,tv-a) ,(io-rep tv-a) ())))))

;; forall a. a -> Int -> a
(define const-t
  `(forall (tybndr (l "a" 0) ,type-lifted) specified ,(arrs tv-a int-box tv-a)))
(define (me occ) `(e "main" "XCall" ,occ))
(define (lib occ) `(e "main" "XLib" ,occ))
(define (lib-var occ) `(var ,(lib occ)))
(define (own-var occ) `(var ,(me occ)))
(define (lib-id occ ty) `(extid ,(lib occ) ,ty lifted vanilla))
(define (own occ) `(tcon ,(me occ)))
(define (top-id occ ty) `(id ,(me occ) ,ty lifted #f))
(define (fun occ ty params body) `(nonrec ,(top-id occ ty) (lam ,params ,body)))
(define (app f . args) `(app ,f ,@args))
;; case e of w { I# r -> r }, an Int e, w and r numbered i and i+1.
(define (unbox-int e i)
  (case-of e (box-id "w" i) int-t
           (list (alt (types-name "I#") (list (int-id "r" (+ i 1))) (loc "r" (+ i 1))))))
;; case e of w { I# n -> n +# x }, an Int e, x the Int# local x%0.
(define (plus-x e)
  (case-of e (box-id "w" 1) int-t
           (list (alt (types-name "I#") (list (int-id "n" 2))
                      (op "+#" (loc "n" 2) (loc "x" 0))))))

`((vhc-core 2)
  (header "main" "XCall" (flags 1 () ()) ((dep "main" "XLib")) () #t)
  ;; data S = S !Int: a strict field
  (data ,(me "S") () ,type-lifted
    ((con ,(me "S") 1 () ()
       ((field one ,int-box lifted (srcbang unpnone strstrict) strict #f))
       ,(own "S") ,(me "S")
       ((reparg ,int-box lifted #t))
       #f)))
  ;; data SF = SF !(Int# -> Int#): a strict fun field
  (data ,(me "SF") () ,type-lifted
    ((con ,(me "SF") 1 () ()
       ((field one ,int-fun lifted (srcbang unpnone strstrict) strict #f))
       ,(own "SF") ,(me "SF")
       ((reparg ,int-fun lifted #t))
       #f)))
  (extid (e "ghc-internal" "GHC.Internal.Magic" "nospec")
    (forall (tybndr (l "a" 0) ,type-lifted) specified (arrow tt many ,tv-a ,tv-a))
    lifted vanilla)
  ,(int-op "+#")
  ,(int-op "quotInt#")
  (extid ,(prim-name "realWorld#") ,state-t zero vanilla)
  (extid ,(types-name "(##)") ,unit-t zero worker)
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
  (extid
    (e "ghc-internal" "GHC.Internal.Types" "I#")
    (arrow tt one
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
    lifted
    worker)
  ,(lib-id "add2" (arrs int-t int-t int-t))
  ,(lib-id "addL" (arrs int-box int-box int-box))
  ,(lib-id "adder" (arrs int-t int-t int-t))
  ,(lib-id "cafF" box-fun)
  ,(lib-id "cafV" int-box)
  ,(lib-id "constL" const-t)
  ,(lib-id "ioN" (arr int-t (io-t int-box)))
  ,(lib-id "one" int-box)
  ,(lib-id "pairSum" (arrs ii-t int-t int-t))
  ,(lib-id "st" (arrs state-t int-t int-t))
  ,(lib-id "twiceL" (arrs box-fun int-box int-box))
  ,(lib-id "unitArg" (arr unit-t int-t))
  (extdecl
    (data
      (e "ghc-internal" "GHC.Internal.Types" "Int")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      ((con
         (e "ghc-internal" "GHC.Internal.Types" "I#")
         1
         ()
         ()
         ((field one
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            int
            (srcbang unpnone strnone)
            lazy
            #f))
         (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
         (e "ghc-internal" "GHC.Internal.Types" "I#")
         ((reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
         #f))))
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
      (e "ghc-internal" "GHC.Internal.Prim" "Int#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))))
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
      (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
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
          (e "ghc-internal" "GHC.Internal.Types" "SumRep")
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
      (e "ghc-internal" "GHC.Internal.Prim" "~R#")
      ((tcb
         (tybndr
           (l "k0" 0)
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
         (named specified))
       (tcb
         (tybndr
           (l "k1" 1)
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
         (named specified))
       (tcb (tybndr (l "a" 2) (tv (l "k0" 0))) anon)
       (tcb (tybndr (l "b" 3) (tv (l "k1" 1))) anon))
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "CONSTRAINT")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "[]")
            (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))))))
  ,io-decl
  ,io-axiom

  ;; useAdd = \x -> add2 x 10#: 2 atoms, a call
  ,(fun "useAdd" int-fun (list (int-id "x" 0))
        (app (lib-var "add2") (loc "x" 0) (int 10)))

  ;; papAdd = \x -> add2 x: 1 atom, a pap
  ,(fun "papAdd" (arr int-t int-fun) (list (int-id "x" 0))
        (app (lib-var "add2") (loc "x" 0)))

  ;; useAdder = \x y -> adder x y: fun 1, so a call then an apply
  ,(fun "useAdder" (arrs int-t int-t int-t) (list (int-id "x" 0) (int-id "y" 1))
        (app (lib-var "adder") (loc "x" 0) (loc "y" 1)))

  ;; useSt = \n -> st realWorld# n: the State# arg is void
  ,(fun "useSt" int-fun (list (int-id "n" 0))
        (app (lib-var "st") (prim "realWorld#") (loc "n" 0)))

  ;; usePair = \a b -> pairSum (# a, b #) 2#: 3 atoms, a call
  ,(fun "usePair" (arrs int-t int-t int-t) (list (int-id "a" 0) (int-id "b" 1))
        (app (lib-var "pairSum") (ii (loc "a" 0) (loc "b" 1)) (int 2)))

  ;; papPair = \a b -> pairSum (# a, b #): 2 atoms of 3, a pap
  ,(fun "papPair" (arrs int-t int-t int-fun) (list (int-id "a" 0) (int-id "b" 1))
        (app (lib-var "pairSum") (ii (loc "a" 0) (loc "b" 1))))

  ;; useUnit = \x -> unitArg (##): (##) is void
  ,(fun "useUnit" int-fun (list (int-id "x" 0))
        (app (lib-var "unitArg") `(var ,(types-name "(##)"))))

  ;; useIO = \n -> case (ioN n |> co) realWorld# of w { (# s, r #) ->
  ;; case r of v { I# k -> k } }: 2 atoms, a call, though the TYPE has
  ;; one arrow
  ,(fun "useIO" int-fun (list (int-id "n" 0))
        (case-of (app `(cast ,(app (lib-var "ioN") (loc "n" 0))
                             (co representational ,(io-t int-box) ,(io-rep int-box)))
                      (prim "realWorld#"))
                 (id "w" 1 (sa-t int-box) sa-rep) int-t
                 (list (alt (types-name "(#,#)")
                            (list (id "s" 2 state-t 'zero) (box-id "r" 3))
                            (case-of (loc "r" 3) (box-id "v" 4) int-t
                                     (list (alt (types-name "I#") (list (int-id "k" 5))
                                                (loc "k" 5))))))))

  ;; useOne = \x -> case one of w { I# n -> n +# x }: one is a
  ;; static_con, so no force
  ,(fun "useOne" int-fun (list (int-id "x" 0)) (plus-x (lib-var "one")))

  ;; mkS = \x -> S one: a strict field, no force
  ,(fun "mkS" (arr int-t (own "S")) (list (int-id "x" 0))
        (app `(var ,(me "S")) (lib-var "one")))

  ;; getS = \s -> case s of w { S i -> case i of v { I# n -> n } }
  ,(fun "getS" (arr (own "S") int-t) (list (id "s" 0 (own "S") 'lifted))
        (case-of (loc "s" 0) (id "w" 1 (own "S") 'lifted) int-t
                 (list (alt (me "S") (list (box-id "i" 2))
                            (case-of (loc "i" 2) (box-id "v" 3) int-t
                                     (list (alt (types-name "I#") (list (int-id "n" 4))
                                                (loc "n" 4))))))))

  ;; useCaf = \x -> case cafV of w { I# n -> n +# x }: a caf, forced
  ,(fun "useCaf" int-fun (list (int-id "x" 0)) (plus-x (lib-var "cafV")))

  ;; useNospec = \x -> case nospec @Int one of w { I# n -> n +# x }:
  ;; nospec is the identity
  ,(fun "useNospec" int-fun (list (int-id "x" 0))
        (plus-x (app `(var (e "ghc-internal" "GHC.Internal.Magic" "nospec"))
                     `(tyarg ,int-box) (lib-var "one"))))

  ;; papTop = add2 5#: a pap of an imported fun, a caf by design (D216)
  (nonrec ,(top-id "papTop" int-fun) ,(app (lib-var "add2") (int 5)))

  ;; Under-applied imported funs as values (S06.T01d).

  ;; letPapI = \x -> let h = add2 x in h 3#: h is a pap, no thunk
  ,(fun "letPapI" int-fun (list (int-id "x" 0))
        `(let (nonrec ,(id "h" 1 int-fun 'lifted) ,(app (lib-var "add2") (loc "x" 0)))
           ,(app (loc "h" 1) (int 3))))

  ;; letPapCon = \n acc -> let h = addL (I# n) in
  ;;   case twiceL h (I# acc) of w { I# r -> r }:
  ;; the con arg is bound outside the pap
  ,(fun "letPapCon" (arrs int-t int-t int-t) (list (int-id "n" 0) (int-id "acc" 1))
        `(let (nonrec ,(id "h" 2 box-fun 'lifted)
                      ,(app (lib-var "addL") (boxed (loc "n" 0))))
           ,(unbox-int (app (lib-var "twiceL") (loc "h" 2) (boxed (loc "acc" 1))) 3)))

  ;; argPap = \x -> case twiceL (addL (I# x)) (I# x) of w { I# r -> r }:
  ;; a lazy arg pap
  ,(fun "argPap" int-fun (list (int-id "x" 0))
        (unbox-int (app (lib-var "twiceL") (app (lib-var "addL") (boxed (loc "x" 0)))
                    (boxed (loc "x" 0)))
               1))

  ;; satLet = \x -> let h = addL (I# x) (I# x) in case h of …:
  ;; saturated, a thunk
  ,(fun "satLet" int-fun (list (int-id "x" 0))
        `(let (nonrec ,(id "h" 1 int-box 'lifted)
                      ,(app (lib-var "addL") (boxed (loc "x" 0)) (boxed (loc "x" 0))))
           ,(unbox-int (loc "h" 1) 2)))

  ;; pairLet = \a b -> let h = pairSum (# a, b #) in h 2#: a tuple
  ;; slot, a thunk
  ,(fun "pairLet" (arrs int-t int-t int-t) (list (int-id "a" 0) (int-id "b" 1))
        `(let (nonrec ,(id "h" 2 int-fun 'lifted)
                      ,(app (lib-var "pairSum") (ii (loc "a" 0) (loc "b" 1))))
           ,(app (loc "h" 2) (int 2))))

  ;; cafLet = \x -> let h = cafF (I# x) in case h of …: a caf head, a
  ;; thunk
  ,(fun "cafLet" int-fun (list (int-id "x" 0))
        `(let (nonrec ,(id "h" 1 int-box 'lifted)
                      ,(app (lib-var "cafF") (boxed (loc "x" 0))))
           ,(unbox-int (loc "h" 1) 2)))

  ;; recPap = \x -> let k = I# x in let rec { h = addL k; t = h k } in
  ;;   case t of …: h a pap of the group, t a thunk
  ,(fun "recPap" int-fun (list (int-id "x" 0))
        `(let (nonrec ,(box-id "k" 1) ,(boxed (loc "x" 0)))
           (let (rec (def ,(id "h" 2 box-fun 'lifted) ,(app (lib-var "addL") (loc "k" 1)))
                     (def ,(box-id "t" 3) ,(app (loc "h" 2) (loc "k" 1))))
             ,(unbox-int (loc "t" 3) 4))))

  ;; pSpec = \x -> let h = add2 (x +# 1#) in h 3#: the +# is
  ;; ok-for-spec, an eval before the pap
  ,(fun "pSpec" int-fun (list (int-id "x" 0))
        `(let (nonrec ,(id "h" 1 int-fun 'lifted)
                      ,(app (lib-var "add2") (op "+#" (loc "x" 0) (int 1))))
           ,(app (loc "h" 1) (int 3))))

  ;; pNoSpec = \x -> let h = add2 (quotInt# x 0#) in 5#: quotInt# can
  ;; fail, so a thunk, never forced
  ,(fun "pNoSpec" int-fun (list (int-id "x" 0))
        `(let (nonrec ,(id "h" 1 int-fun 'lifted)
                      ,(app (lib-var "add2") (op "quotInt#" (loc "x" 0) (int 0))))
           ,(int 5)))

  ;; pRecUnl = \x -> let rec { h = add2 (x +# 1#) } in h 3#: an
  ;; unlifted non-trivial arg in a rec group, a thunk
  ,(fun "pRecUnl" int-fun (list (int-id "x" 0))
        `(let (rec (def ,(id "h" 1 int-fun 'lifted)
                        ,(app (lib-var "add2") (op "+#" (loc "x" 0) (int 1)))))
           ,(app (loc "h" 1) (int 3))))

  ;; pAlias = \x -> let g = add2 in let h = g x in h 3#: a local alias
  ;; of an imported fun, a pap of add2
  ,(fun "pAlias" int-fun (list (int-id "x" 0))
        `(let (nonrec ,(id "g" 1 (arrs int-t int-t int-t) 'lifted) ,(lib-var "add2"))
           (let (nonrec ,(id "h" 2 int-fun 'lifted) ,(app (loc "g" 1) (loc "x" 0)))
             ,(app (loc "h" 2) (int 3)))))

  ;; pRecArg = \x -> let k = I# x in let rec { h = addL t; t = addL k k }
  ;;   in case h k of …: a pap whose arg is a thunk of its group
  ,(fun "pRecArg" int-fun (list (int-id "x" 0))
        `(let (nonrec ,(box-id "k" 1) ,(boxed (loc "x" 0)))
           (let (rec (def ,(id "h" 2 box-fun 'lifted) ,(app (lib-var "addL") (loc "t" 3)))
                     (def ,(box-id "t" 3)
                          ,(app (lib-var "addL") (loc "k" 1) (loc "k" 1))))
             ,(unbox-int (app (loc "h" 2) (loc "k" 1)) 4))))

  ;; sfPap = \x -> case SF (add2 x) of w { SF f -> f 3# }: a pap in a
  ;; strict field, no force
  ,(fun "sfPap" int-fun (list (int-id "x" 0))
        (case-of (app `(var ,(me "SF")) (app (lib-var "add2") (loc "x" 0)))
                 (id "w" 1 (own "SF") 'lifted) int-t
                 (list (alt (me "SF") (list (id "f" 2 int-fun 'lifted))
                            (app (loc "f" 2) (int 3))))))

  ;; polyPap = \x -> let h = constL @Int (I# x) in case h (I# 0#) of …:
  ;; a polymorphic fun, its slot from the type arg
  ,(fun "polyPap" int-fun (list (int-id "x" 0))
        `(let (nonrec ,(id "h" 1 box-fun 'lifted)
                      ,(app (lib-var "constL") `(tyarg ,int-box) (boxed (loc "x" 0))))
           ,(unbox-int (app (loc "h" 1) (boxed (int 0))) 2)))

  ;; Own alias tops of imported names (S06.T01e): a call in the module
  ;; calls the target.

  ;; incA = add2: an alias top, a caf
  (nonrec ,(top-id "incA" (arrs int-t int-t int-t)) ,(lib-var "add2"))
  ;; useIncA = \x -> incA x 1#: a call of add2
  ,(fun "useIncA" int-fun (list (int-id "x" 0))
        (app (own-var "incA") (loc "x" 0) (int 1)))
  ;; letIncA = \x -> let h = incA x in h 2#: h a pap of add2
  ,(fun "letIncA" int-fun (list (int-id "x" 0))
        `(let (nonrec ,(id "h" 1 int-fun 'lifted) ,(app (own-var "incA") (loc "x" 0)))
           ,(app (loc "h" 1) (int 2))))
  ;; cafA = cafF; useCafA = \x -> case cafA (I# x) of w { I# r -> r }:
  ;; cafF is forced (an imported caf), then an apply
  (nonrec ,(top-id "cafA" box-fun) ,(lib-var "cafF"))
  ,(fun "useCafA" int-fun (list (int-id "x" 0))
        (unbox-int (app (own-var "cafA") (boxed (loc "x" 0))) 1)))
