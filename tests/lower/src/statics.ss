;;; The source of tests/lower/statics.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
'((vhc-core 2)
  (header "main" "Statics" (flags 1 () ()) ((dep "ghc-internal" "GHC.Internal.Base")) () #t)
  (class
    (e "main" "Statics" "UC")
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
      (e "ghc-internal" "GHC.Internal.Prim" "CONSTRAINT")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    0
    (con
      (e "main" "Statics" "C:UC")
      1
      ()
      ()
      ((field many
         (arrow tt many (tv (l "a" 0)) (tv (l "a" 0)))
         lifted
         (srcbang unpnone strnone)
         lazy
         #f))
      (tcon (e "main" "Statics" "UC") (tv (l "a" 0)))
      (e "main" "Statics" "C:UC")
      ((reparg (arrow tt many (tv (l "a" 0)) (tv (l "a" 0))) lifted #f))
      #f)
    #t)

  ;; data T = A | B T
  (data
    (e "main" "Statics" "T")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Statics" "A")
       1
       ()
       ()
       ()
       (tcon (e "main" "Statics" "T"))
       (e "main" "Statics" "A")
       ()
       #f)
     (con
       (e "main" "Statics" "B")
       2
       ()
       ()
       ((field many
          (tcon (e "main" "Statics" "T"))
          lifted
          (srcbang unpnone strnone)
          lazy
          #f))
       (tcon (e "main" "Statics" "T"))
       (e "main" "Statics" "B")
       ((reparg (tcon (e "main" "Statics" "T")) lifted #f))
       #f)))

  ;; data TN = TNS Addr#: as TrName
  (data
    (e "main" "Statics" "TN")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Statics" "TNS")
       1
       ()
       ()
       ((field many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
          addr
          (srcbang unpnone strnone)
          lazy
          #f))
       (tcon (e "main" "Statics" "TN"))
       (e "main" "Statics" "TNS")
       ((reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")) addr #f))
       #f)))

  ;; data TC = TC Word64# Word64# T TN Int# T: as TyCon
  (data
    (e "main" "Statics" "TC")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Statics" "TC")
       1
       ()
       ()
       ((field many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word64#"))
          word64
          (srcbang unpnone strnone)
          lazy
          #f)
        (field many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word64#"))
          word64
          (srcbang unpnone strnone)
          lazy
          #f)
        (field many
          (tcon (e "main" "Statics" "T"))
          lifted
          (srcbang unpnone strnone)
          lazy
          #f)
        (field many
          (tcon (e "main" "Statics" "TN"))
          lifted
          (srcbang unpnone strnone)
          lazy
          #f)
        (field many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          int
          (srcbang unpnone strnone)
          lazy
          #f)
        (field many
          (tcon (e "main" "Statics" "T"))
          lifted
          (srcbang unpnone strnone)
          lazy
          #f))
       (tcon (e "main" "Statics" "TC"))
       (e "main" "Statics" "TC")
       ((reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word64#")) word64 #f)
        (reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word64#")) word64 #f)
        (reparg (tcon (e "main" "Statics" "T")) lifted #f)
        (reparg (tcon (e "main" "Statics" "TN")) lifted #f)
        (reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
        (reparg (tcon (e "main" "Statics" "T")) lifted #f))
       #f)))

  ;; data S = S Int# !(T -> T)
  (data
    (e "main" "Statics" "S")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Statics" "S")
       1
       ()
       ()
       ((field many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          int
          (srcbang unpnone strnone)
          lazy
          #f)
        (field many
          (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T")))
          lifted
          (srcbang unpnone strstrict)
          strict
          #f))
       (tcon (e "main" "Statics" "S"))
       (e "main" "Statics" "S")
       ((reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
        (reparg
          (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T")))
          lifted
          #t))
       #f)))

  ;; data K2 = K2 (T -> T) T: as a dict
  (data
    (e "main" "Statics" "K2")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Statics" "K2")
       1
       ()
       ()
       ((field many
          (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T")))
          lifted
          (srcbang unpnone strnone)
          lazy
          #f)
        (field many
          (tcon (e "main" "Statics" "T"))
          lifted
          (srcbang unpnone strnone)
          lazy
          #f))
       (tcon (e "main" "Statics" "K2"))
       (e "main" "Statics" "K2")
       ((reparg
          (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T")))
          lifted
          #f)
        (reparg (tcon (e "main" "Statics" "T")) lifted #f))
       #f)))

  ;; data U = UR: as UnsafeEquality
  (data
    (e "main" "Statics" "U")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Statics" "UR")
       1
       ()
       ()
       ()
       (tcon (e "main" "Statics" "U"))
       (e "main" "Statics" "UR")
       ()
       #f)))
  (extid
    (e "ghc-internal" "GHC.Internal.Base" "const")
    (forall
      (tybndr
        (l "a" 0)
        (tcon
          (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
      specified
      (forall
        (tybndr
          (l "b" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow tt many (tv (l "a" 0)) (arrow tt many (tv (l "b" 1)) (tv (l "a" 0))))))
    lifted
    vanilla)
  (extid
    (e "ghc-internal" "GHC.Internal.Types" "(##)")
    (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
    zero
    worker)
  (extid
    (e "ghc-internal" "GHC.Internal.Types" ":")
    (forall
      (tybndr
        (l "a" 0)
        (tcon
          (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
      specified
      (arrow tt one
        (tv (l "a" 0))
        (arrow tt one
          (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tv (l "a" 0)))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tv (l "a" 0))))))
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
      (e "ghc-internal" "GHC.Internal.Prim" "Word64#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Word64Rep")))))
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
  (dictsel (e "main" "Statics" "op") (e "main" "Statics" "UC") 0)

  ;; a0 = A
  (nonrec
    (id (e "main" "Statics" "a0") (tcon (e "main" "Statics" "T")) lifted #f)
    (var (e "main" "Statics" "A")))

  ;; nm = TNS "Shape"#: static
  (nonrec
    (id (e "main" "Statics" "nm") (tcon (e "main" "Statics" "TN")) lifted #f)
    (app (var (e "main" "Statics" "TNS")) (lit (string #vu8(83 104 97 112 101)))))

  ;; tc = TC w1 w2 a0 nm 0# a0: static, the word64s above 2^63 exact
  (nonrec
    (id (e "main" "Statics" "tc") (tcon (e "main" "Statics" "TC")) lifted #f)
    (app
      (var (e "main" "Statics" "TC"))
      (lit (num word64 15249990373676710204))
      (lit (num word64 13069428008618533387))
      (var (e "main" "Statics" "a0"))
      (var (e "main" "Statics" "nm"))
      (lit (num int 0))
      (var (e "main" "Statics" "a0"))))

  ;; tcS = TC w1 w2 a0 (TNS "Shape"#) 0# a0: a nested con, a CAF
  (nonrec
    (id (e "main" "Statics" "tcS") (tcon (e "main" "Statics" "TC")) lifted #f)
    (app
      (var (e "main" "Statics" "TC"))
      (lit (num word64 15249990373676710204))
      (lit (num word64 13069428008618533387))
      (var (e "main" "Statics" "a0"))
      (app (var (e "main" "Statics" "TNS")) (lit (string #vu8(83 104 97 112 101))))
      (lit (num int 0))
      (var (e "main" "Statics" "a0"))))

  ;; one = I# 1#
  (nonrec
    (id
      (e "main" "Statics" "one")
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
      lifted
      #f)
    (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 1))))

  ;; xs = 1 : xs: a CAF (I# 1# is no atom)
  (rec
    (def
      (id
        (e "main" "Statics" "xs")
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        lifted
        #f)
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" ":"))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 1)))
        (var (e "main" "Statics" "xs")))))

  ;; ys = one : ys: static, its lazy field the top itself
  (rec
    (def
      (id
        (e "main" "Statics" "ys")
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        lifted
        #f)
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" ":"))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (var (e "main" "Statics" "one"))
        (var (e "main" "Statics" "ys")))))

  ;; g1 = \t -> t
  (nonrec
    (id
      (e "main" "Statics" "g1")
      (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T")))
      lifted
      #f)
    (lam ((id (l "t" 0) (tcon (e "main" "Statics" "T")) lifted #f)) (var (l "t" 0))))

  ;; ca = g1 cb; cb = g1 ca: two CAFs
  (rec
    (def
      (id (e "main" "Statics" "ca") (tcon (e "main" "Statics" "T")) lifted #f)
      (app (var (e "main" "Statics" "g1")) (var (e "main" "Statics" "cb"))))
    (def
      (id (e "main" "Statics" "cb") (tcon (e "main" "Statics" "T")) lifted #f)
      (app (var (e "main" "Statics" "g1")) (var (e "main" "Statics" "ca")))))

  ;; dk = K2 m1 m2; m1 = \t -> t; m2 = g1 dk: a con, a fun and a CAF
  (rec
    (def
      (id (e "main" "Statics" "dk") (tcon (e "main" "Statics" "K2")) lifted #f)
      (app
        (var (e "main" "Statics" "K2"))
        (var (e "main" "Statics" "m1"))
        (var (e "main" "Statics" "m2"))))
    (def
      (id
        (e "main" "Statics" "m1")
        (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T")))
        lifted
        #f)
      (lam ((id (l "t" 0) (tcon (e "main" "Statics" "T")) lifted #f)) (var (l "t" 0))))
    (def
      (id (e "main" "Statics" "m2") (tcon (e "main" "Statics" "T")) lifted #f)
      (app (var (e "main" "Statics" "g1")) (var (e "main" "Statics" "dk")))))

  ;; op, the UC selector
  (nonrec
    (id
      (e "main" "Statics" "op")
      (forall
        (tybndr
          (l "a" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow ct many
          (tcon (e "main" "Statics" "UC") (tv (l "a" 0)))
          (arrow tt many (tv (l "a" 0)) (tv (l "a" 0)))))
      lifted
      #f)
    (lam
      ((tybndr
         (l "a" 1)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
       (id (l "d" 2) (tcon (e "main" "Statics" "UC") (tv (l "a" 1))) lifted #f))
      (app (var (e "main" "Statics" "op")) (tyarg (tv (l "a" 1))) (var (l "d" 2)))))

  ;; $fUCT = C:UC @T $cop; $cop = \x -> op @T $fUCT x: a CAF alias and a fun
  (rec
    (def
      (id
        (e "main" "Statics" "$fUCT")
        (tcon (e "main" "Statics" "UC") (tcon (e "main" "Statics" "T")))
        lifted
        #f)
      (app
        (var (e "main" "Statics" "C:UC"))
        (tyarg (tcon (e "main" "Statics" "T")))
        (var (e "main" "Statics" "$cop"))))
    (def
      (id
        (e "main" "Statics" "$cop")
        (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T")))
        lifted
        #f)
      (lam
        ((id (l "x" 0) (tcon (e "main" "Statics" "T")) lifted #f))
        (app
          (var (e "main" "Statics" "op"))
          (tyarg (tcon (e "main" "Statics" "T")))
          (var (e "main" "Statics" "$fUCT"))
          (var (l "x" 0))))))

  ;; $WUR = UR; proof = $WUR |> co: a CAF alias of a static top
  (nonrec
    (id (e "main" "Statics" "$WUR") (tcon (e "main" "Statics" "U")) lifted #f)
    (var (e "main" "Statics" "UR")))
  (rec
    (def
      (id (e "main" "Statics" "proof") (tcon (e "main" "Statics" "U")) lifted #f)
      (cast
        (var (e "main" "Statics" "$WUR"))
        (co representational
          (tcon (e "main" "Statics" "U"))
          (tcon (e "main" "Statics" "U"))))))

  ;; selfx = selfx
  (rec
    (def
      (id (e "main" "Statics" "selfx") (tcon (e "main" "Statics" "T")) lifted #f)
      (var (e "main" "Statics" "selfx"))))

  ;; f2 = \n t -> t; p = f2 3#: a static pap; sp = S 0# p: static (a pap is a value)
  (nonrec
    (id
      (e "main" "Statics" "f2")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T"))))
      lifted
      #f)
    (lam
      ((id (l "n" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "t" 1) (tcon (e "main" "Statics" "T")) lifted #f))
      (var (l "t" 1))))
  (nonrec
    (id
      (e "main" "Statics" "p")
      (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T")))
      lifted
      #f)
    (app (var (e "main" "Statics" "f2")) (lit (num int 3))))
  (nonrec
    (id (e "main" "Statics" "sp") (tcon (e "main" "Statics" "S")) lifted #f)
    (app (var (e "main" "Statics" "S")) (lit (num int 0)) (var (e "main" "Statics" "p"))))

  ;; useP = \t -> p: p is not forced
  (nonrec
    (id
      (e "main" "Statics" "useP")
      (arrow tt many
        (tcon (e "main" "Statics" "T"))
        (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T"))))
      lifted
      #f)
    (lam
      ((id (l "t" 0) (tcon (e "main" "Statics" "T")) lifted #f))
      (var (e "main" "Statics" "p"))))

  ;; f0 = \u t -> t; p0 = f0 (##): a CAF ((##) is no static atom)
  (nonrec
    (id
      (e "main" "Statics" "f0")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
        (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T"))))
      lifted
      #f)
    (lam
      ((id (l "u" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#")) zero #f)
       (id (l "t" 1) (tcon (e "main" "Statics" "T")) lifted #f))
      (var (l "t" 1))))
  (nonrec
    (id
      (e "main" "Statics" "p0")
      (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T")))
      lifted
      #f)
    (app
      (var (e "main" "Statics" "f0"))
      (var (e "ghc-internal" "GHC.Internal.Types" "(##)"))))

  ;; pe = const @T @T a0: imported, a CAF
  (nonrec
    (id
      (e "main" "Statics" "pe")
      (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T")))
      lifted
      #f)
    (app
      (var (e "ghc-internal" "GHC.Internal.Base" "const"))
      (tyarg (tcon (e "main" "Statics" "T")))
      (tyarg (tcon (e "main" "Statics" "T")))
      (var (e "main" "Statics" "a0"))))

  ;; p2 = f2: a CAF alias
  (nonrec
    (id
      (e "main" "Statics" "p2")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T"))))
      lifted
      #f)
    (var (e "main" "Statics" "f2")))

  ;; f2s = \a t -> t; pp = f2s "P"#: a static pap of a str atom
  (nonrec
    (id
      (e "main" "Statics" "f2s")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
        (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T"))))
      lifted
      #f)
    (lam
      ((id (l "a" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")) addr #f)
       (id (l "t" 1) (tcon (e "main" "Statics" "T")) lifted #f))
      (var (l "t" 1))))
  (nonrec
    (id
      (e "main" "Statics" "pp")
      (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T")))
      lifted
      #f)
    (app (var (e "main" "Statics" "f2s")) (lit (string #vu8(80)))))

  ;; f3 = \x t -> t; s1 = S 0# pz; pz = f3 s1: a cycle through a strict field
  ;; and a pap arg, a static con and a static pap
  (nonrec
    (id
      (e "main" "Statics" "f3")
      (arrow tt many
        (tcon (e "main" "Statics" "S"))
        (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "main" "Statics" "S")) lifted #f)
       (id (l "t" 1) (tcon (e "main" "Statics" "T")) lifted #f))
      (var (l "t" 1))))
  (rec
    (def
      (id (e "main" "Statics" "s1") (tcon (e "main" "Statics" "S")) lifted #f)
      (app (var (e "main" "Statics" "S")) (lit (num int 0)) (var (e "main" "Statics" "pz"))))
    (def
      (id
        (e "main" "Statics" "pz")
        (arrow tt many (tcon (e "main" "Statics" "T")) (tcon (e "main" "Statics" "T")))
        lifted
        #f)
      (app (var (e "main" "Statics" "f3")) (var (e "main" "Statics" "s1"))))))
