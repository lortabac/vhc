;;; The source of tests/lower/joins.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
'((vhc-core 2)
  (header "main" "Joins"
    (flags 1 () ())
    ((dep "ghc-internal" "GHC.Internal.Base"))
    ((export nsvar (e "main" "Joins" "expF")))
    #t)
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "+#")
    (arrow tt many
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
    lifted
    primop)
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "quotInt#")
    (arrow tt many
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
    lifted
    primop)
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "seq")
    (forall
      (tybndr (l "r" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
      inferred
      (forall
        (tybndr
          (l "a" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (forall
          (tybndr
            (l "b" 2)
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "r" 0))))
          specified
          (arrow tt many (tv (l "a" 1)) (arrow tt many (tv (l "b" 2)) (tv (l "b" 2)))))))
    lifted
    vanilla)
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
    (e "ghc-internal" "GHC.Internal.Types" "False")
    (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
    lifted
    worker)
  (extid
    (e "ghc-internal" "GHC.Internal.Types" "I#")
    (arrow tt one
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
    lifted
    worker)
  (extid
    (e "ghc-internal" "GHC.Internal.Types" "True")
    (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
    lifted
    worker)
  (extdecl
    (data
      (e "ghc-internal" "GHC.Internal.Types" "Bool")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      ((con
         (e "ghc-internal" "GHC.Internal.Types" "False")
         1
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
         (e "ghc-internal" "GHC.Internal.Types" "False")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "True")
         2
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
         (e "ghc-internal" "GHC.Internal.Types" "True")
         ()
         #f))))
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

  ;; inc = \x -> x
  (nonrec
    (id
      (e "main" "Joins" "inc")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (var (l "x" 0))))

  ;; mk = \x -> 0#
  (nonrec
    (id
      (e "main" "Joins" "mk")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (lit (num int 0))))

  ;; ap = \g y -> g y
  (nonrec
    (id
      (e "main" "Joins" "ap")
      (arrow tt many
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id
         (l "g" 0)
         (arrow tt many
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f)
       (id (l "y" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app (var (l "g" 0)) (var (l "y" 1)))))

  ;; shared = \b c -> let fail = \ds -> I# 0# in
  ;;   case b of { False -> fail (##); True -> case c of { False -> fail (##); True -> I# 1# } }
  (nonrec
    (id
      (e "main" "Joins" "shared")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "b" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
       (id (l "c" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f))
      (let
        (nonrec
          (id
            (l "fail" 2)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            lifted
            #f)
          (lam
            ((id (l "ds" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#")) zero #f))
            (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 0)))))
        (case
          (var (l "b" 0))
          (id (l "w" 4) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          ((alt
             (acon (e "ghc-internal" "GHC.Internal.Types" "False"))
             ()
             (app (var (l "fail" 2)) (var (e "ghc-internal" "GHC.Internal.Types" "(##)"))))
           (alt
             (acon (e "ghc-internal" "GHC.Internal.Types" "True"))
             ()
             (case
               (var (l "c" 1))
               (id
                 (l "w" 5)
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                 lifted
                 #f)
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
               ((alt
                  (acon (e "ghc-internal" "GHC.Internal.Types" "False"))
                  ()
                  (app
                    (var (l "fail" 2))
                    (var (e "ghc-internal" "GHC.Internal.Types" "(##)"))))
                (alt
                  (acon (e "ghc-internal" "GHC.Internal.Types" "True"))
                  ()
                  (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 1))))))))))))

  ;; nested = \b c -> let fail1 = \ds -> I# 0# in case b of
  ;;   { False -> fail1 (##)
  ;;   ; True -> let fail2 = \ds -> case c of { False -> fail1 (##); True -> I# 1# } in
  ;;             case c of { False -> fail2 (##); True -> I# 2# } }
  (nonrec
    (id
      (e "main" "Joins" "nested")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "b" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
       (id (l "c" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f))
      (let
        (nonrec
          (id
            (l "fail" 2)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            lifted
            #f)
          (lam
            ((id (l "ds" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#")) zero #f))
            (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 0)))))
        (case
          (var (l "b" 0))
          (id (l "w" 4) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          ((alt
             (acon (e "ghc-internal" "GHC.Internal.Types" "False"))
             ()
             (app (var (l "fail" 2)) (var (e "ghc-internal" "GHC.Internal.Types" "(##)"))))
           (alt
             (acon (e "ghc-internal" "GHC.Internal.Types" "True"))
             ()
             (let
               (nonrec
                 (id
                   (l "fail" 5)
                   (arrow tt many
                     (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
                     (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
                   lifted
                   #f)
                 (lam
                   ((id
                      (l "ds" 6)
                      (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
                      zero
                      #f))
                   (case
                     (var (l "c" 1))
                     (id
                       (l "w" 7)
                       (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                       lifted
                       #f)
                     (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                     ((alt
                        (acon (e "ghc-internal" "GHC.Internal.Types" "False"))
                        ()
                        (app
                          (var (l "fail" 2))
                          (var (e "ghc-internal" "GHC.Internal.Types" "(##)"))))
                      (alt
                        (acon (e "ghc-internal" "GHC.Internal.Types" "True"))
                        ()
                        (app
                          (var (e "ghc-internal" "GHC.Internal.Types" "I#"))
                          (lit (num int 1))))))))
               (case
                 (var (l "c" 1))
                 (id
                   (l "w" 8)
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                   lifted
                   #f)
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                 ((alt
                    (acon (e "ghc-internal" "GHC.Internal.Types" "False"))
                    ()
                    (app
                      (var (l "fail" 5))
                      (var (e "ghc-internal" "GHC.Internal.Types" "(##)"))))
                  (alt
                    (acon (e "ghc-internal" "GHC.Internal.Types" "True"))
                    ()
                    (app
                      (var (e "ghc-internal" "GHC.Internal.Types" "I#"))
                      (lit (num int 2)))))))))))))

  ;; loop = \x -> letrec go = \n -> case n of w { False -> go True; True -> w } in go x
  (nonrec
    (id
      (e "main" "Joins" "loop")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f))
      (let
        (rec
          (def
            (id
              (l "go" 1)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
              lifted
              #f)
            (lam
              ((id
                 (l "n" 2)
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                 lifted
                 #f))
              (case
                (var (l "n" 2))
                (id
                  (l "w" 3)
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                  lifted
                  #f)
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                ((alt
                   (acon (e "ghc-internal" "GHC.Internal.Types" "False"))
                   ()
                   (app
                     (var (l "go" 1))
                     (var (e "ghc-internal" "GHC.Internal.Types" "True"))))
                 (alt
                   (acon (e "ghc-internal" "GHC.Internal.Types" "True"))
                   ()
                   (var (l "w" 3))))))))
        (app (var (l "go" 1)) (var (l "x" 0))))))

  ;; evenOdd = \x -> letrec ev = \n -> case n of { False -> True; True -> od False }
  ;;                        od = \m -> case m of { False -> False; True -> ev False } in ev x
  (nonrec
    (id
      (e "main" "Joins" "evenOdd")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f))
      (let
        (rec
          (def
            (id
              (l "ev" 1)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
              lifted
              #f)
            (lam
              ((id
                 (l "n" 2)
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                 lifted
                 #f))
              (case
                (var (l "n" 2))
                (id
                  (l "w" 3)
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                  lifted
                  #f)
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                ((alt
                   (acon (e "ghc-internal" "GHC.Internal.Types" "False"))
                   ()
                   (var (e "ghc-internal" "GHC.Internal.Types" "True")))
                 (alt
                   (acon (e "ghc-internal" "GHC.Internal.Types" "True"))
                   ()
                   (app
                     (var (l "od" 4))
                     (var (e "ghc-internal" "GHC.Internal.Types" "False"))))))))
          (def
            (id
              (l "od" 4)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
              lifted
              #f)
            (lam
              ((id
                 (l "m" 5)
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                 lifted
                 #f))
              (case
                (var (l "m" 5))
                (id
                  (l "w" 6)
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                  lifted
                  #f)
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                ((alt
                   (acon (e "ghc-internal" "GHC.Internal.Types" "False"))
                   ()
                   (var (e "ghc-internal" "GHC.Internal.Types" "False")))
                 (alt
                   (acon (e "ghc-internal" "GHC.Internal.Types" "True"))
                   ()
                   (app
                     (var (l "ev" 1))
                     (var (e "ghc-internal" "GHC.Internal.Types" "False")))))))))
        (app (var (l "ev" 1)) (var (l "x" 0))))))

  ;; mixed = \x -> letrec f = \y -> f y; e = \z -> f z in e: e escapes, so no joinrec
  (nonrec
    (id
      (e "main" "Joins" "mixed")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f))
      (let
        (rec
          (def
            (id
              (l "f" 1)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
              lifted
              #f)
            (lam
              ((id
                 (l "y" 2)
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                 lifted
                 #f))
              (app (var (l "f" 1)) (var (l "y" 2)))))
          (def
            (id
              (l "e" 3)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
              lifted
              #f)
            (lam
              ((id
                 (l "z" 4)
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                 lifted
                 #f))
              (app (var (l "f" 1)) (var (l "z" 4))))))
        (var (l "e" 3)))))

  ;; lazyRet = \b x -> let y = inc x in case b of { False -> y; True -> y }
  (nonrec
    (id
      (e "main" "Joins" "lazyRet")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "b" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
          (app (var (e "main" "Joins" "inc")) (var (l "x" 1))))
        (case
          (var (l "b" 0))
          (id (l "w" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          ((alt (acon (e "ghc-internal" "GHC.Internal.Types" "False")) () (var (l "y" 2)))
           (alt (acon (e "ghc-internal" "GHC.Internal.Types" "True")) () (var (l "y" 2))))))))

  ;; intHash = \b n -> let y = n +# 2# in case b of { False -> y; True -> 0# }
  (nonrec
    (id
      (e "main" "Joins" "intHash")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
      lifted
      #f)
    (lam
      ((id (l "b" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
       (id (l "n" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (let
        (nonrec
          (id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
          (app
            (var (e "ghc-internal" "GHC.Internal.Prim" "+#"))
            (var (l "n" 1))
            (lit (num int 2))))
        (case
          (var (l "b" 0))
          (id (l "w" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          ((alt (acon (e "ghc-internal" "GHC.Internal.Types" "False")) () (var (l "y" 2)))
           (alt (acon (e "ghc-internal" "GHC.Internal.Types" "True")) () (lit (num int 0))))))))

  ;; intHash2 = \b n -> let y = (n +# 1#) +# 2# in case b of { False -> y; True -> 0# }:
  ;; a nested eval, still ok for speculation
  (nonrec
    (id
      (e "main" "Joins" "intHash2")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
      lifted
      #f)
    (lam
      ((id (l "b" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
       (id (l "n" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (let
        (nonrec
          (id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
          (app
            (var (e "ghc-internal" "GHC.Internal.Prim" "+#"))
            (app
              (var (e "ghc-internal" "GHC.Internal.Prim" "+#"))
              (var (l "n" 1))
              (lit (num int 1)))
            (lit (num int 2))))
        (case
          (var (l "b" 0))
          (id (l "w" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          ((alt (acon (e "ghc-internal" "GHC.Internal.Types" "False")) () (var (l "y" 2)))
           (alt (acon (e "ghc-internal" "GHC.Internal.Types" "True")) () (lit (num int 0))))))))

  ;; callLet = \b x -> let y = mk x in case b of { False -> y; True -> 0# }: a call, so
  ;; it stays an eval
  (nonrec
    (id
      (e "main" "Joins" "callLet")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
      lifted
      #f)
    (lam
      ((id (l "b" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
          (app (var (e "main" "Joins" "mk")) (var (l "x" 1))))
        (case
          (var (l "b" 0))
          (id (l "w" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          ((alt (acon (e "ghc-internal" "GHC.Internal.Types" "False")) () (var (l "y" 2)))
           (alt (acon (e "ghc-internal" "GHC.Internal.Types" "True")) () (lit (num int 0))))))))

  ;; quot3 = \b y -> let x = quotInt# y 3# in case b of { False -> x; True -> 0# }:
  ;; can_fail, so it stays an eval
  (nonrec
    (id
      (e "main" "Joins" "quot3")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
      lifted
      #f)
    (lam
      ((id (l "b" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
       (id (l "y" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (let
        (nonrec
          (id (l "x" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
          (app
            (var (e "ghc-internal" "GHC.Internal.Prim" "quotInt#"))
            (var (l "y" 1))
            (lit (num int 3))))
        (case
          (var (l "b" 0))
          (id (l "w" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          ((alt (acon (e "ghc-internal" "GHC.Internal.Types" "False")) () (var (l "x" 2)))
           (alt (acon (e "ghc-internal" "GHC.Internal.Types" "True")) () (lit (num int 0))))))))

  ;; scrutThunk = \x -> let y = inc x in case y of w { _ -> inc w }
  (nonrec
    (id
      (e "main" "Joins" "scrutThunk")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id (l "y" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
          (app (var (e "main" "Joins" "inc")) (var (l "x" 0))))
        (case
          (var (l "y" 1))
          (id (l "w" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          ((alt default () (app (var (e "main" "Joins" "inc")) (var (l "w" 2)))))))))

  ;; mixedUse = \b x -> let y = inc x in case b of { False -> y; True -> inc y }
  (nonrec
    (id
      (e "main" "Joins" "mixedUse")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "b" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
          (app (var (e "main" "Joins" "inc")) (var (l "x" 1))))
        (case
          (var (l "b" 0))
          (id (l "w" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          ((alt (acon (e "ghc-internal" "GHC.Internal.Types" "False")) () (var (l "y" 2)))
           (alt
             (acon (e "ghc-internal" "GHC.Internal.Types" "True"))
             ()
             (app (var (e "main" "Joins" "inc")) (var (l "y" 2)))))))))

  ;; captured = \x -> let y = inc x in let z = inc y in z
  (nonrec
    (id
      (e "main" "Joins" "captured")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id (l "y" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
          (app (var (e "main" "Joins" "inc")) (var (l "x" 0))))
        (let
          (nonrec
            (id (l "z" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
            (app (var (e "main" "Joins" "inc")) (var (l "y" 1))))
          (var (l "z" 2))))))

  ;; inThunk = \x -> let f = \y -> y in inc (f x)
  (nonrec
    (id
      (e "main" "Joins" "inThunk")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id
            (l "f" 1)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            lifted
            #f)
          (lam
            ((id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
            (var (l "y" 2))))
        (app (var (e "main" "Joins" "inc")) (app (var (l "f" 1)) (var (l "x" 0)))))))

  ;; inScrut = \x -> let f = \y -> y in case f x of w { _ -> inc w }
  (nonrec
    (id
      (e "main" "Joins" "inScrut")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id
            (l "f" 1)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            lifted
            #f)
          (lam
            ((id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
            (var (l "y" 2))))
        (case
          (app (var (l "f" 1)) (var (l "x" 0)))
          (id (l "w" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          ((alt default () (app (var (e "main" "Joins" "inc")) (var (l "w" 3)))))))))

  ;; overApp = \x -> let f = \y -> inc in f x x
  (nonrec
    (id
      (e "main" "Joins" "overApp")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id
            (l "f" 1)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
            lifted
            #f)
          (lam
            ((id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
            (var (e "main" "Joins" "inc"))))
        (app (var (l "f" 1)) (var (l "x" 0)) (var (l "x" 0))))))

  ;; someTail = \x -> let f = \y -> y in case f x of w { _ -> f w }
  (nonrec
    (id
      (e "main" "Joins" "someTail")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id
            (l "f" 1)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            lifted
            #f)
          (lam
            ((id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
            (var (l "y" 2))))
        (case
          (app (var (l "f" 1)) (var (l "x" 0)))
          (id (l "w" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          ((alt default () (app (var (l "f" 1)) (var (l "w" 3)))))))))

  ;; dead = \x -> let f = \y -> y in x
  (nonrec
    (id
      (e "main" "Joins" "dead")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id
            (l "f" 1)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            lifted
            #f)
          (lam
            ((id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
            (var (l "y" 2))))
        (var (l "x" 0)))))

  ;; papRet = \x -> let f = \y z -> y in f x
  (nonrec
    (id
      (e "main" "Joins" "papRet")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id
            (l "f" 1)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
            lifted
            #f)
          (lam
            ((id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
             (id (l "z" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
            (var (l "y" 2))))
        (app (var (l "f" 1)) (var (l "x" 0))))))

  ;; asArg = \x -> let f = \y -> y in ap f x
  (nonrec
    (id
      (e "main" "Joins" "asArg")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id
            (l "f" 1)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            lifted
            #f)
          (lam
            ((id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
            (var (l "y" 2))))
        (app (var (e "main" "Joins" "ap")) (var (l "f" 1)) (var (l "x" 0))))))

  ;; inEval = \b x y -> case (let k = \m -> m in case b of { False -> k x; True -> k y })
  ;;                    of r { _ -> inc r }
  (nonrec
    (id
      (e "main" "Joins" "inEval")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
      lifted
      #f)
    (lam
      ((id (l "b" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
       (id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (case
        (let
          (nonrec
            (id
              (l "k" 3)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (lam
              ((id (l "m" 4) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
              (var (l "m" 4))))
          (case
            (var (l "b" 0))
            (id (l "w" 5) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            ((alt
               (acon (e "ghc-internal" "GHC.Internal.Types" "False"))
               ()
               (app (var (l "k" 3)) (var (l "x" 1))))
             (alt
               (acon (e "ghc-internal" "GHC.Internal.Types" "True"))
               ()
               (app (var (l "k" 3)) (var (l "y" 2)))))))
        (id (l "w" 6) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt default () (app (var (e "main" "Joins" "inc")) (var (l "w" 6))))))))

  ;; seqJoin = \a x -> let k = \m -> m in seq a (k x)
  (nonrec
    (id
      (e "main" "Joins" "seqJoin")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "a" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id
            (l "k" 2)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            lifted
            #f)
          (lam
            ((id (l "m" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
            (var (l "m" 3))))
        (app
          (var (e "ghc-internal" "GHC.Internal.Prim" "seq"))
          (tyarg
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (var (l "a" 0))
          (app (var (l "k" 2)) (var (l "x" 1)))))))

  ;; alias = \b x y -> let k = \m -> m in let g = k in case b of { False -> g x; True -> g y }
  (nonrec
    (id
      (e "main" "Joins" "alias")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
      lifted
      #f)
    (lam
      ((id (l "b" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
       (id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id
            (l "k" 3)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            lifted
            #f)
          (lam
            ((id (l "m" 4) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
            (var (l "m" 4))))
        (let
          (nonrec
            (id
              (l "g" 5)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (var (l "k" 3)))
          (case
            (var (l "b" 0))
            (id (l "w" 6) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            ((alt
               (acon (e "ghc-internal" "GHC.Internal.Types" "False"))
               ()
               (app (var (l "g" 5)) (var (l "x" 1))))
             (alt
               (acon (e "ghc-internal" "GHC.Internal.Types" "True"))
               ()
               (app (var (l "g" 5)) (var (l "y" 2))))))))))

  ;; tupParam = \b x -> let k = \t -> case t of { (# a, c #) -> c } in
  ;;                    case b of { False -> k (# 1#, x #); True -> k (# 2#, x #) }
  (nonrec
    (id
      (e "main" "Joins" "tupParam")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "b" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id
            (l "k" 2)
            (arrow tt many
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            lifted
            #f)
          (lam
            ((id
               (l "t" 3)
               (tcon
                 (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
                 (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                   (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
                 (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
               (tuple int lifted)
               #f))
            (case
              (var (l "t" 3))
              (id
                (l "w" 4)
                (tcon
                  (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                    (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
                (tuple int lifted)
                #f)
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              ((alt
                 (acon (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
                 ((id (l "a" 5) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
                  (id
                    (l "c" 6)
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                    lifted
                    #f))
                 (var (l "c" 6)))))))
        (case
          (var (l "b" 0))
          (id (l "w" 7) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          ((alt
             (acon (e "ghc-internal" "GHC.Internal.Types" "False"))
             ()
             (app
               (var (l "k" 2))
               (app
                 (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
                 (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
                 (tyarg
                   (tprom
                     (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                     (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
                 (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
                 (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
                 (lit (num int 1))
                 (var (l "x" 1)))))
           (alt
             (acon (e "ghc-internal" "GHC.Internal.Types" "True"))
             ()
             (app
               (var (l "k" 2))
               (app
                 (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
                 (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
                 (tyarg
                   (tprom
                     (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                     (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
                 (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
                 (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
                 (lit (num int 2))
                 (var (l "x" 1))))))))))

  ;; tupRet = \b x -> let k = \m -> (# 1#, m #) in case b of { False -> k x; True -> k x }
  (nonrec
    (id
      (e "main" "Joins" "tupRet")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
      lifted
      #f)
    (lam
      ((id (l "b" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id
            (l "k" 2)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
            lifted
            #f)
          (lam
            ((id (l "m" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
            (app
              (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
              (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
              (tyarg
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
              (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
              (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              (lit (num int 1))
              (var (l "m" 3)))))
        (case
          (var (l "b" 0))
          (id (l "w" 4) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          ((alt
             (acon (e "ghc-internal" "GHC.Internal.Types" "False"))
             ()
             (app (var (l "k" 2)) (var (l "x" 1))))
           (alt
             (acon (e "ghc-internal" "GHC.Internal.Types" "True"))
             ()
             (app (var (l "k" 2)) (var (l "x" 1)))))))))

  ;; lamRet = \b x -> let k = \m n -> m in case b of { False -> k x; True -> k x }
  (nonrec
    (id
      (e "main" "Joins" "lamRet")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
      lifted
      #f)
    (lam
      ((id (l "b" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id
            (l "k" 2)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
            lifted
            #f)
          (lam
            ((id (l "m" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
             (id (l "n" 4) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
            (var (l "m" 3))))
        (case
          (var (l "b" 0))
          (id (l "w" 5) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f)
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          ((alt
             (acon (e "ghc-internal" "GHC.Internal.Types" "False"))
             ()
             (app (var (l "k" 2)) (var (l "x" 1))))
           (alt
             (acon (e "ghc-internal" "GHC.Internal.Types" "True"))
             ()
             (app (var (l "k" 2)) (var (l "x" 1)))))))))

  ;; expF = \x -> x (exported); locF = \x -> x; useTops = \x -> expF (locF x)
  (nonrec
    (id
      (e "main" "Joins" "expF")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (var (l "x" 0))))
  (nonrec
    (id
      (e "main" "Joins" "locF")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (var (l "x" 0))))
  (nonrec
    (id
      (e "main" "Joins" "useTops")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "main" "Joins" "expF"))
        (app (var (e "main" "Joins" "locF")) (var (l "x" 0)))))))
