;;; The source of tests/codegen/tuples.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; Unboxed tuples and sums (values), and joins: tests/unit/codegen.ss
;;; compiles it, loads it and calls the tops.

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
(define (me occ) `(e "main" "Tup" ,occ))
(define (own occ) `(tcon ,(me occ)))
(define (top occ) `(var ,(me occ)))
(define (loc occ n) `(var (l ,occ ,n)))
(define (id occ n ty rep) `(id (l ,occ ,n) ,ty ,rep #f))
(define (box-id occ n) (id occ n int-box 'lifted))
(define (int-id occ n) (id occ n int-t 'int))
(define (int n) `(lit (num int ,n)))
(define (top-id occ ty) `(id ,(me occ) ,ty lifted #f))
(define (fun occ ty params body) `(nonrec ,(top-id occ ty) (lam ,params ,body)))
(define (int-op occ) `(extid ,(prim-name occ) ,(arrs int-t int-t int-t) lifted primop))
(define (op occ a b) `(app ,(prim occ) ,a ,b))

;; (# Int#, Int# #), its rep, and the tuple con applied to a and b.
(define ii-t `(tcon ,(types-name "Tuple2#") ,int-rr ,int-rr ,int-t ,int-t))
(define ii-rep '(tuple int int))
(define (ii a b)
  `(app (var ,(types-name "(#,#)")) (tyarg ,int-rr) (tyarg ,int-rr) (tyarg ,int-t)
        (tyarg ,int-t) ,a ,b))
;; (# State# RealWorld, Int# #) and its con.
(define si-t `(tcon ,(types-name "Tuple2#") ,zero-rr ,int-rr ,state-t ,int-t))
(define (si a b)
  `(app (var ,(types-name "(#,#)")) (tyarg ,zero-rr) (tyarg ,int-rr) (tyarg ,state-t)
        (tyarg ,int-t) ,a ,b))
;; (# (# #) | Int #)
(define sum-t `(tcon ,(types-name "Sum2#") ,zero-rr ,lifted-rr ,unit-t ,int-box))
(define (sum-con occ a)
  `(app (var ,(types-name occ)) (tyarg ,zero-rr) (tyarg ,lifted-rr) (tyarg ,unit-t)
        (tyarg ,int-box) ,a))
(define unit-v `(var ,(types-name "(##)")))

;; case e of b { alts }, the result of type ty.
(define (case-of e b ty alts) `(case ,e ,b ,ty ,alts))
(define (alt occ bs rhs) `(alt (acon ,occ) ,bs ,rhs))
(define (lit-alt n rhs) `(alt (alit (num int ,n)) () ,rhs))
(define (default-alt rhs) `(alt default () ,rhs))
;; case e of b { (# p, q #) -> rhs } on a (# Int#, Int# #).
(define (ii-case e b p q rhs)
  (case-of e (id "w" b ii-t ii-rep) int-t
           (list (alt (types-name "(#,#)") (list (int-id "p" p) (int-id "q" q)) rhs))))
;; let x :: ty = rhs in body
(define (let1 x n ty rhs body) `(let (nonrec ,(id x n ty 'lifted) ,rhs) ,body))
;; case b of { DEFAULT -> other; 0# -> zero } on an Int#.
(define (if0 b n zero other ty)
  (case-of b (int-id "c" n) ty (list (default-alt other) (lit-alt 0 zero))))

;; data P = P Int Int: a record con with two lazy fields.
(define p-field
  `(field one ,int-box lifted (srcbang unpnone strnone) lazy #f))
(define p-decl
  `(data ,(me "P") () ,type-lifted
     ((con ,(me "P") 1 () () (,p-field ,p-field) ,(own "P") ,(me "P")
        ((reparg ,int-box lifted #f) (reparg ,int-box lifted #f))
        #f))))

`((vhc-core 2)
  (header "main" "Tup" (flags 1 () ()) () () #t)
  ,p-decl
  ,(int-op "*#")
  ,(int-op "+#")
  ,(int-op "-#")
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "quotRemInt#")
    (arrow tt many
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))))
    lifted
    primop)
  (extid ,(prim-name "realWorld#") ,state-t zero vanilla)
  (extid
    (e "ghc-internal" "GHC.Internal.Types" "(# _| #)")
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
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
                (tv (l "k0" 0))
                (tv (l "k1" 1))
                (tv (l "a" 2))
                (tv (l "b" 3))))))))
    lifted
    worker)
  (extid
    (e "ghc-internal" "GHC.Internal.Types" "(# |_ #)")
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
              (tv (l "b" 3))
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
                (tv (l "k0" 0))
                (tv (l "k1" 1))
                (tv (l "a" 2))
                (tv (l "b" 3))))))))
    lifted
    worker)
  (extid
    (e "ghc-internal" "GHC.Internal.Types" "(##)")
    (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
    zero
    worker)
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

  ;; qr = \x y -> quotRemInt# x y: a prim in a fun tail, 2 values
  ,(fun "qr" (arrs int-t int-t ii-t) (list (int-id "x" 0) (int-id "y" 1))
        (op "quotRemInt#" (loc "x" 0) (loc "y" 1)))

  ;; useQr = \x y -> case qr x y of w { (# p, q #) -> p *# 100# +# q }
  ,(fun "useQr" (arrs int-t int-t int-t) (list (int-id "x" 0) (int-id "y" 1))
        (ii-case `(app ,(top "qr") ,(loc "x" 0) ,(loc "y" 1)) 2 3 4
                 (op "+#" (op "*#" (loc "p" 3) (int 100)) (loc "q" 4))))

  ;; inlQr = \x y -> case quotRemInt# x y of w { (# p, q #) -> p *# 100# +# q }
  ,(fun "inlQr" (arrs int-t int-t int-t) (list (int-id "x" 0) (int-id "y" 1))
        (ii-case (op "quotRemInt#" (loc "x" 0) (loc "y" 1)) 2 3 4
                 (op "+#" (op "*#" (loc "p" 3) (int 100)) (loc "q" 4))))

  ;; ret = \n s -> (# s, n #): one value, n
  ,(fun "ret" (arrs int-t state-t si-t) (list (int-id "n" 0) (id "s" 1 state-t 'zero))
        (si (loc "s" 1) (loc "n" 0)))

  ;; useRet = \n -> case ret n realWorld# of w { (# s1, a #) -> a +# 1# }
  ,(fun "useRet" (arr int-t int-t) (list (int-id "n" 0))
        (case-of `(app ,(top "ret") ,(loc "n" 0) ,(prim "realWorld#"))
                 (id "w" 1 si-t '(tuple zero int)) int-t
                 (list (alt (types-name "(#,#)")
                            (list (id "s" 2 state-t 'zero) (int-id "a" 3))
                            (op "+#" (loc "a" 3) (int 1))))))

  ;; uret = \x -> (##): all zero, one value
  ,(fun "uret" (arr int-t unit-t) (list (int-id "x" 0)) unit-v)

  ;; useU = \x -> case uret x of w { (##) -> x }
  ,(fun "useU" (arr int-t int-t) (list (int-id "x" 0))
        (case-of `(app ,(top "uret") ,(loc "x" 0)) (id "w" 1 unit-t 'zero) int-t
                 (list (alt (types-name "(##)") '() (loc "x" 0)))))

  ;; tailQr = \x y -> qr x y: a tail call of a producer
  ,(fun "tailQr" (arrs int-t int-t ii-t) (list (int-id "x" 0) (int-id "y" 1))
        `(app ,(top "qr") ,(loc "x" 0) ,(loc "y" 1)))

  ;; useTail = \x y -> case tailQr x y of w { (# p, q #) -> p -# q }
  ,(fun "useTail" (arrs int-t int-t int-t) (list (int-id "x" 0) (int-id "y" 1))
        (ii-case `(app ,(top "tailQr") ,(loc "x" 0) ,(loc "y" 1)) 2 3 4
                 (op "-#" (loc "p" 3) (loc "q" 4))))

  ;; appT = \f x -> case f x of w { (# p, q #) -> p +# q }: an apply that
  ;; returns 2 values
  ,(fun "appT" (arrs (arr int-t ii-t) int-t int-t)
        (list (id "f" 0 (arr int-t ii-t) 'lifted) (int-id "x" 1))
        (ii-case `(app ,(loc "f" 0) ,(loc "x" 1)) 2 3 4
                 (op "+#" (loc "p" 3) (loc "q" 4))))

  ;; useApp = \x y -> appT (qr x) y: through a pap
  ,(fun "useApp" (arrs int-t int-t int-t) (list (int-id "x" 0) (int-id "y" 1))
        `(app ,(top "appT") (app ,(top "qr") ,(loc "x" 0)) ,(loc "y" 1)))

  ;; mk5 = \x -> (# (##) | #): tag 1 and a pointer dummy, 2 values
  ,(fun "mk5" (arr int-box sum-t) (list (box-id "x" 0)) (sum-con "(# _| #)" unit-v))

  ;; mkB = \x -> (# | x #): tag 2 and x
  ,(fun "mkB" (arr int-box sum-t) (list (box-id "x" 0)) (sum-con "(# |_ #)" (loc "x" 0)))

  ;; cs5 = \f s -> case s of w { (# u | #) -> f u; (# | x #) -> x }
  ,(fun "cs5" (arrs (arr unit-t int-box) sum-t int-box)
        (list (id "f" 0 (arr unit-t int-box) 'lifted) (id "s" 1 sum-t '(sum word lifted)))
        (case-of (loc "s" 1) (id "w" 2 sum-t '(sum word lifted)) int-box
                 (list (alt (types-name "(# _| #)") (list (id "u" 3 unit-t 'zero))
                            `(app ,(loc "f" 0) ,(loc "u" 3)))
                       (alt (types-name "(# |_ #)") (list (box-id "x" 4)) (loc "x" 4)))))

  ;; rt5 = \f x -> cs5 f (mk5 x): the sum round trip
  ,(fun "rt5" (arrs (arr unit-t int-box) int-box int-box)
        (list (id "f" 0 (arr unit-t int-box) 'lifted) (box-id "x" 1))
        `(app ,(top "cs5") ,(loc "f" 0) (app ,(top "mk5") ,(loc "x" 1))))

  ;; rtB = \f x -> cs5 f (mkB x)
  ,(fun "rtB" (arrs (arr unit-t int-box) int-box int-box)
        (list (id "f" 0 (arr unit-t int-box) 'lifted) (box-id "x" 1))
        `(app ,(top "cs5") ,(loc "f" 0) (app ,(top "mkB") ,(loc "x" 1))))

  ;; shared = \b c -> let fail = \ds -> 0# in case b of { DEFAULT -> case
  ;; c of { DEFAULT -> 1#; 0# -> fail (##) }; 0# -> fail (##) }: the
  ;; desugarer's failure branch, an unlifted nullary join
  ,(fun "shared" (arrs int-t int-t int-t) (list (int-id "b" 0) (int-id "c" 1))
        (let1 "fail" 2 (arr unit-t int-t) `(lam (,(id "ds" 3 unit-t 'zero)) ,(int 0))
              (if0 (loc "b" 0) 4 `(app ,(loc "fail" 2) ,unit-v)
                   (if0 (loc "c" 1) 5 `(app ,(loc "fail" 2) ,unit-v) (int 1) int-t)
                   int-t)))

  ;; inc = \x -> case x of w { I# n -> I# (n +# 1#) }
  ,(fun "inc" (arr int-box int-box) (list (box-id "x" 0))
        (case-of (loc "x" 0) (box-id "w" 1) int-box
                 (list (alt (types-name "I#") (list (int-id "n" 2))
                            `(app (var ,(types-name "I#"))
                                  ,(op "+#" (loc "n" 2) (int 1)))))))

  ;; tj = \b x -> let y = inc x in case b of { DEFAULT -> y; 0# -> y }:
  ;; a thunk only used in tails, a nullary join
  ,(fun "tj" (arrs int-t int-box int-box) (list (int-id "b" 0) (box-id "x" 1))
        (let1 "y" 2 int-box `(app ,(top "inc") ,(loc "x" 1))
              (if0 (loc "b" 0) 3 (loc "y" 2) (loc "y" 2) int-box)))

  ;; count = \n -> letrec go = \i acc -> case i of { DEFAULT -> go (i -# 1#)
  ;; (acc +# 2#); 0# -> acc } in go n 0#: a joinrec loop
  ,(fun "count" (arr int-t int-t) (list (int-id "n" 0))
        `(let (rec (def ,(id "go" 1 (arrs int-t int-t int-t) 'lifted)
                        (lam (,(int-id "i" 2) ,(int-id "acc" 3))
                          ,(if0 (loc "i" 2) 4 (loc "acc" 3)
                                `(app ,(loc "go" 1) ,(op "-#" (loc "i" 2) (int 1))
                                      ,(op "+#" (loc "acc" 3) (int 2)))
                                int-t))))
           (app ,(loc "go" 1) ,(loc "n" 0) ,(int 0))))

  ;; inEval = \b x y -> case (let k = \m -> m +# 1# in case b of
  ;; { DEFAULT -> k y; 0# -> k x }) of r { DEFAULT -> r *# 2# }: a join
  ;; in an eval rhs
  ,(fun "inEval" (arrs int-t int-t int-t int-t)
        (list (int-id "b" 0) (int-id "x" 1) (int-id "y" 2))
        (case-of (let1 "k" 3 (arr int-t int-t)
                       `(lam (,(int-id "m" 4)) ,(op "+#" (loc "m" 4) (int 1)))
                       (if0 (loc "b" 0) 5 `(app ,(loc "k" 3) ,(loc "x" 1))
                            `(app ,(loc "k" 3) ,(loc "y" 2)) int-t))
                 (int-id "r" 6) int-t (list (default-alt (op "*#" (loc "r" 6) (int 2))))))

  ;; inLv = \b x -> case (let k = \m -> (# m, m +# 1# #) in case b of
  ;; { DEFAULT -> k (x +# 10#); 0# -> k x }) of w { (# p, q #) -> p *# q }:
  ;; a join in a let-values rhs, 2 values
  ,(fun "inLv" (arrs int-t int-t int-t) (list (int-id "b" 0) (int-id "x" 1))
        (ii-case (let1 "k" 2 (arr int-t ii-t)
                       `(lam (,(int-id "m" 3))
                          ,(ii (loc "m" 3) (op "+#" (loc "m" 3) (int 1))))
                       (if0 (loc "b" 0) 4 `(app ,(loc "k" 2) ,(loc "x" 1))
                            `(app ,(loc "k" 2) ,(op "+#" (loc "x" 1) (int 10))) ii-t))
                 5 6 7 (op "*#" (loc "p" 6) (loc "q" 7))))

  ;; wbJ = \b p -> case p of w { P a c -> let k = \ds -> case a of v
  ;; { I# n -> n } in case b of { DEFAULT -> k (##); 0# -> k (##) } }:
  ;; a is forced in a join rhs, so it is written back
  ,(fun "wbJ" (arrs int-t (own "P") int-t)
        (list (int-id "b" 0) (id "p" 1 (own "P") 'lifted))
        (case-of (loc "p" 1) (id "w" 2 (own "P") 'lifted) int-t
                 (list (alt (me "P") (list (box-id "a" 3) (box-id "c" 4))
                            (let1 "k" 5 (arr unit-t int-t)
                                  `(lam (,(id "ds" 6 unit-t 'zero))
                                     ,(case-of (loc "a" 3) (box-id "v" 7) int-t
                                               (list (alt (types-name "I#")
                                                          (list (int-id "n" 8))
                                                          (loc "n" 8)))))
                                  (if0 (loc "b" 0) 9 `(app ,(loc "k" 5) ,unit-v)
                                       `(app ,(loc "k" 5) ,unit-v) int-t))))))

  ;; mkP = \a c -> P a c
  ,(fun "mkP" (arrs int-box int-box (own "P")) (list (box-id "a" 0) (box-id "c" 1))
        `(app (var ,(me "P")) ,(loc "a" 0) ,(loc "c" 1)))

  ;; clo = \b x y -> let k = \m -> ((m +# x) *# y) -# (m *# m) in case b
  ;; of { DEFAULT -> k 2#; 0# -> k 1# }: a join with free vars and two
  ;; jumps, for the closure test
  ,(fun "clo" (arrs int-t int-t int-t int-t)
        (list (int-id "b" 0) (int-id "x" 1) (int-id "y" 2))
        (let1 "k" 3 (arr int-t int-t)
              `(lam (,(int-id "m" 4))
                 ,(op "-#" (op "*#" (op "+#" (loc "m" 4) (loc "x" 1)) (loc "y" 2))
                      (op "*#" (loc "m" 4) (loc "m" 4))))
              (if0 (loc "b" 0) 5 `(app ,(loc "k" 3) ,(int 1)) `(app ,(loc "k" 3) ,(int 2))
                   int-t)))

  ;; esc = \x y -> let f = \m -> (m +# x) *# y in f: f escapes, a closure
  ;; per call (the negative control)
  ,(fun "esc" (arrs int-t int-t (arr int-t int-t)) (list (int-id "x" 0) (int-id "y" 1))
        (let1 "f" 2 (arr int-t int-t)
              `(lam (,(int-id "m" 3))
                 ,(op "*#" (op "+#" (loc "m" 3) (loc "x" 0)) (loc "y" 1)))
              (loc "f" 2))))
