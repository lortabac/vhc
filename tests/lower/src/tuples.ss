;;; The source of tests/lower/tuples.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
'((vhc-core 2)
  (header "main" "Tuples" (flags 1 () ()) ((dep "ghc-internal" "GHC.Internal.Base")) () #t)
  (data
    (e "main" "Tuples" "P")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Tuples" "P")
       1
       ()
       ()
       ((field one
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tuple int lifted)
          (srcbang unpnone strnone)
          strict
          #f))
       (tcon (e "main" "Tuples" "P"))
       (e "main" "Tuples" "P")
       ((reparg
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tuple int lifted)
          #t))
       #f)))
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
    (e "ghc-internal" "GHC.Internal.Types" "D#")
    (arrow tt one
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Double")))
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
    (e "ghc-internal" "GHC.Internal.Types" "MkSolo#")
    (forall
      (tybndr (l "k" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
      specified
      (forall
        (tybndr
          (l "a" 1)
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k" 0))))
        specified
        (arrow tt one
          (tv (l "a" 1))
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Solo#")
            (tv (l "k" 0))
            (tv (l "a" 1))))))
    lifted
    worker)
  (extdecl
    (data
      (e "ghc-internal" "GHC.Internal.Types" "Double")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      ((con
         (e "ghc-internal" "GHC.Internal.Types" "D#")
         1
         ()
         ()
         ((field one
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
            double
            (srcbang unpnone strnone)
            lazy
            #f))
         (tcon (e "ghc-internal" "GHC.Internal.Types" "Double"))
         (e "ghc-internal" "GHC.Internal.Types" "D#")
         ((reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")) double #f))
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

  ;; qr = \x y -> case quotRemInt# x y of w { (# q, r #) -> I# (q +# r) }
  (nonrec
    (id
      (e "main" "Tuples" "qr")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "y" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (case
        (app
          (var (e "ghc-internal" "GHC.Internal.Prim" "quotRemInt#"))
          (var (l "x" 0))
          (var (l "y" 1)))
        (id
          (l "w" 2)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
          (tuple int int)
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
           ((id (l "q" 3) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
            (id (l "r" 4) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
           (app
             (var (e "ghc-internal" "GHC.Internal.Types" "I#"))
             (app
               (var (e "ghc-internal" "GHC.Internal.Prim" "+#"))
               (var (l "q" 3))
               (var (l "r" 4)))))))))

  ;; qrt = \x y -> quotRemInt# x y: in tail, the prim stays
  (nonrec
    (id
      (e "main" "Tuples" "qrt")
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
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "y" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "quotRemInt#"))
        (var (l "x" 0))
        (var (l "y" 1)))))

  ;; ret = \x s -> (# s, x #): values, x not forced
  (nonrec
    (id
      (e "main" "Tuples" "ret")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "State#")
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "[]")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "State#")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
       (id
         (l "s" 1)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "State#")
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
         zero
         #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "[]")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
        (tyarg
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "State#")
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (var (l "s" 1))
        (var (l "x" 0)))))

  ;; bnd = \m k s -> case m s of w { (# s1, a #) -> k a s1 }
  (nonrec
    (id
      (e "main" "Tuples" "bnd")
      (arrow tt many
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "State#")
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "[]")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "State#")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
        (arrow tt many
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (arrow tt many
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "State#")
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
                (tcon
                  (e "ghc-internal" "GHC.Internal.Prim" "State#")
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
          (arrow tt many
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "State#")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "State#")
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))))
      lifted
      #f)
    (lam
      ((id
         (l "m" 0)
         (arrow tt many
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "State#")
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
           (tcon
             (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" "[]")
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
             (tcon
               (e "ghc-internal" "GHC.Internal.Prim" "State#")
               (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
         lifted
         #f)
       (id
         (l "k" 1)
         (arrow tt many
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
           (arrow tt many
             (tcon
               (e "ghc-internal" "GHC.Internal.Prim" "State#")
               (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
             (tcon
               (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "[]")
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                 (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
               (tcon
                 (e "ghc-internal" "GHC.Internal.Prim" "State#")
                 (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
         lifted
         #f)
       (id
         (l "s" 2)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "State#")
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
         zero
         #f))
      (case
        (app (var (l "m" 0)) (var (l "s" 2)))
        (id
          (l "w" 3)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "[]")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "State#")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tuple zero lifted)
          #f)
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "[]")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "State#")
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
           ((id
              (l "s" 4)
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "State#")
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
              zero
              #f)
            (id (l "x" 5) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
           (app (var (l "k" 1)) (var (l "x" 5)) (var (l "s" 4))))))))

  ;; kc = \x s -> case ret x s of w { (# s1, a #) -> a }: a known call, a forced
  (nonrec
    (id
      (e "main" "Tuples" "kc")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "State#")
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
       (id
         (l "s" 1)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "State#")
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
         zero
         #f))
      (case
        (app (var (e "main" "Tuples" "ret")) (var (l "x" 0)) (var (l "s" 1)))
        (id
          (l "w" 2)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "[]")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "State#")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tuple zero lifted)
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
           ((id
              (l "s" 3)
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "State#")
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
              zero
              #f)
            (id (l "x" 4) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
           (var (l "x" 4)))))))

  ;; tp = \t -> case t of w { (# a, b #) -> b }: two params
  (nonrec
    (id
      (e "main" "Tuples" "tp")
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
         (l "t" 0)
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
        (var (l "t" 0))
        (id
          (l "w" 1)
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
           ((id (l "a" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
            (id (l "x" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
           (var (l "x" 3)))))))

  ;; pass = \t -> tp t: a tuple var passed on
  (nonrec
    (id
      (e "main" "Tuples" "pass")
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
         (l "t" 0)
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
      (app (var (e "main" "Tuples" "tp")) (var (l "t" 0)))))

  ;; inl = \x y -> tp (# x, y #): inline atoms
  (nonrec
    (id
      (e "main" "Tuples" "inl")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "main" "Tuples" "tp"))
        (app
          (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
          (tyarg
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (var (l "x" 0))
          (var (l "x" 1))))))

  ;; gx = \g x -> tp (g x): a let-values, then the call
  (nonrec
    (id
      (e "main" "Tuples" "gx")
      (arrow tt many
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
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app (var (e "main" "Tuples" "tp")) (app (var (l "g" 0)) (var (l "x" 1))))))

  ;; unk = \f t -> f t: an unknown callee, its param rep from its TYPE
  (nonrec
    (id
      (e "main" "Tuples" "unk")
      (arrow tt many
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
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id
         (l "f" 0)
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
       (id
         (l "t" 1)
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
      (app (var (l "f" 0)) (var (l "t" 1)))))

  ;; unkn = \f n -> f n: the same with a nested tuple
  (nonrec
    (id
      (e "main" "Tuples" "unkn")
      (arrow tt many
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" ":")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
              (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "State#")
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" ":")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
              (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "State#")
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id
         (l "f" 0)
         (arrow tt many
           (tcon
             (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" ":")
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                   (tprom
                     (e "ghc-internal" "GHC.Internal.Types" "[]")
                     (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" ":")
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                   (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                   (tprom
                     (e "ghc-internal" "GHC.Internal.Types" "[]")
                     (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
             (tcon
               (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "[]")
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
               (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
               (tcon
                 (e "ghc-internal" "GHC.Internal.Prim" "State#")
                 (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
               (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f)
       (id
         (l "n" 1)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
           (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" ":")
               (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "[]")
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" ":")
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                 (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "[]")
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
           (tcon
             (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" "[]")
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
             (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
             (tcon
               (e "ghc-internal" "GHC.Internal.Prim" "State#")
               (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))
         (tuple int (tuple zero double))
         #f))
      (app (var (l "f" 0)) (var (l "n" 1)))))

  ;; tp2 = \t z -> z
  (nonrec
    (id
      (e "main" "Tuples" "tp2")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id
         (l "t" 0)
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
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (var (l "x" 1))))

  ;; pp = \x y -> tp2 (# x, y #): a pap of three atoms
  (nonrec
    (id
      (e "main" "Tuples" "pp")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "main" "Tuples" "tp2"))
        (app
          (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
          (tyarg
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (var (l "x" 0))
          (var (l "x" 1))))))

  ;; tpf = \t -> let f = \z -> z in f: arity 1, returns a fun
  (nonrec
    (id
      (e "main" "Tuples" "tpf")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id
         (l "t" 0)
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
            ((id (l "x" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
            (var (l "x" 2))))
        (var (l "f" 1)))))

  ;; ov = \x y z -> tpf (# x, y #) z: over-applied, split after the tuple
  (nonrec
    (id
      (e "main" "Tuples" "ov")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
       (id (l "x" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "main" "Tuples" "tpf"))
        (app
          (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
          (tyarg
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (var (l "x" 0))
          (var (l "x" 1)))
        (var (l "x" 2)))))

  ;; nmk = \i s d -> (# i, (# s, d #) #): nested, values of three
  (nonrec
    (id
      (e "main" "Tuples" "nmk")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "State#")
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" ":")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                    (tprom
                      (e "ghc-internal" "GHC.Internal.Types" "[]")
                      (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" ":")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                    (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                    (tprom
                      (e "ghc-internal" "GHC.Internal.Types" "[]")
                      (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
                (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                (tcon
                  (e "ghc-internal" "GHC.Internal.Prim" "State#")
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")))))))
      lifted
      #f)
    (lam
      ((id (l "i" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id
         (l "s" 1)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "State#")
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
         zero
         #f)
       (id (l "d" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")) double #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" ":")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
        (tyarg
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "[]")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "State#")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))
        (var (l "i" 0))
        (app
          (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
          (tyarg
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "[]")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep")))
          (tyarg
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "State#")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld"))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")))
          (var (l "s" 1))
          (var (l "d" 2))))))

  ;; nds = \n -> case n of w { (# i, p #) -> case p of w2 { (# s, d #) -> D# d } }
  (nonrec
    (id
      (e "main" "Tuples" "nds")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" ":")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "[]")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "State#")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Double")))
      lifted
      #f)
    (lam
      ((id
         (l "n" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
           (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" ":")
               (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "[]")
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" ":")
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                 (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "[]")
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
           (tcon
             (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" "[]")
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
             (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
             (tcon
               (e "ghc-internal" "GHC.Internal.Prim" "State#")
               (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))
         (tuple int (tuple zero double))
         #f))
      (case
        (var (l "n" 0))
        (id
          (l "w" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" ":")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
              (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "State#")
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))
          (tuple int (tuple zero double))
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Double"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
           ((id (l "i" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
            (id
              (l "p" 3)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
                (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                (tcon
                  (e "ghc-internal" "GHC.Internal.Prim" "State#")
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")))
              (tuple zero double)
              #f))
           (case
             (var (l "p" 3))
             (id
               (l "w" 4)
               (tcon
                 (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                   (tprom
                     (e "ghc-internal" "GHC.Internal.Types" "[]")
                     (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
                 (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                 (tcon
                   (e "ghc-internal" "GHC.Internal.Prim" "State#")
                   (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
                 (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")))
               (tuple zero double)
               #f)
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Double"))
             ((alt
                (acon (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
                ((id
                   (l "s" 5)
                   (tcon
                     (e "ghc-internal" "GHC.Internal.Prim" "State#")
                     (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
                   zero
                   #f)
                 (id
                   (l "d" 6)
                   (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
                   double
                   #f))
                (app (var (e "ghc-internal" "GHC.Internal.Types" "D#")) (var (l "d" 6)))))))))))

  ;; nwh = \n -> case n of w { (# i, p #) -> nds w }: the case binder whole
  (nonrec
    (id
      (e "main" "Tuples" "nwh")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" ":")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "[]")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "State#")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Double")))
      lifted
      #f)
    (lam
      ((id
         (l "n" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
           (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" ":")
               (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "[]")
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" ":")
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                 (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "[]")
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
           (tcon
             (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" "[]")
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
             (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
             (tcon
               (e "ghc-internal" "GHC.Internal.Prim" "State#")
               (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))
         (tuple int (tuple zero double))
         #f))
      (case
        (var (l "n" 0))
        (id
          (l "w" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" ":")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
              (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "State#")
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))
          (tuple int (tuple zero double))
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Double"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
           ((id (l "i" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
            (id
              (l "p" 3)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
                (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                (tcon
                  (e "ghc-internal" "GHC.Internal.Prim" "State#")
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")))
              (tuple zero double)
              #f))
           (app (var (e "main" "Tuples" "nds")) (var (l "w" 1))))))))

  ;; one = \x -> (# x #): a 1-tuple, x not forced
  (nonrec
    (id
      (e "main" "Tuples" "one")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Solo#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "MkSolo#"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (var (l "x" 0)))))

  ;; un1 = \o -> case o of w { (# x #) -> x }: x forced
  (nonrec
    (id
      (e "main" "Tuples" "un1")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Solo#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "o" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Solo#")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         (tuple lifted)
         #f))
      (case
        (var (l "o" 0))
        (id
          (l "w" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Solo#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tuple lifted)
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "MkSolo#"))
           ((id (l "x" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
           (var (l "x" 2)))))))

  ;; zz = \s t -> (# s, t #): all zero
  (nonrec
    (id
      (e "main" "Tuples" "zz")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Prim" "State#")
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "State#")
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "[]")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "[]")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "State#")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "State#")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld"))))))
      lifted
      #f)
    (lam
      ((id
         (l "s" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "State#")
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
         zero
         #f)
       (id
         (l "s" 1)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "State#")
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
         zero
         #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "[]")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "[]")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))))
        (tyarg
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "State#")
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld"))))
        (tyarg
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "State#")
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld"))))
        (var (l "s" 0))
        (var (l "s" 1)))))

  ;; uarg = \f -> f (##)
  (nonrec
    (id
      (e "main" "Tuples" "uarg")
      (arrow tt many
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "f" 0)
         (arrow tt many
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app (var (l "f" 0)) (var (e "ghc-internal" "GHC.Internal.Types" "(##)")))))

  ;; uret = \x -> (##)
  (nonrec
    (id
      (e "main" "Tuples" "uret")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (var (e "ghc-internal" "GHC.Internal.Types" "(##)"))))

  ;; ucase = \u x -> case u of w { (##) -> x }
  (nonrec
    (id
      (e "main" "Tuples" "ucase")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "u" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#")) zero #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (case
        (var (l "u" 0))
        (id (l "w" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#")) zero #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt (acon (e "ghc-internal" "GHC.Internal.Types" "(##)")) () (var (l "x" 1)))))))

  ;; lt1 = \x y -> let t = (# x, y #) in tp t: no IR binding
  (nonrec
    (id
      (e "main" "Tuples" "lt1")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id
            (l "t" 2)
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
          (app
            (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
            (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
            (tyarg
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
            (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
            (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            (var (l "x" 0))
            (var (l "x" 1))))
        (app (var (e "main" "Tuples" "tp")) (var (l "t" 2))))))

  ;; lt2 = \x -> let t = quotRemInt# x 3# in case t of w { (# q, r #) -> I# q }
  (nonrec
    (id
      (e "main" "Tuples" "lt2")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (let
        (nonrec
          (id
            (l "t" 1)
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
            (tuple int int)
            #f)
          (app
            (var (e "ghc-internal" "GHC.Internal.Prim" "quotRemInt#"))
            (var (l "x" 0))
            (lit (num int 3))))
        (case
          (var (l "t" 1))
          (id
            (l "w" 2)
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
            (tuple int int)
            #f)
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          ((alt
             (acon (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
             ((id (l "q" 3) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
              (id (l "r" 4) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
             (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (var (l "q" 3)))))))))

  ;; lb = \x -> let f = \y -> (# y, y #) in case f x of w { (# a, b #) -> I# a }
  (nonrec
    (id
      (e "main" "Tuples" "lb")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (let
        (nonrec
          (id
            (l "f" 1)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
            lifted
            #f)
          (lam
            ((id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
            (app
              (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
              (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
              (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
              (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
              (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
              (var (l "y" 2))
              (var (l "y" 2)))))
        (case
          (app (var (l "f" 1)) (var (l "x" 0)))
          (id
            (l "w" 3)
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
            (tuple int int)
            #f)
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          ((alt
             (acon (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
             ((id (l "a" 4) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
              (id (l "b" 5) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
             (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (var (l "a" 4)))))))))

  ;; ue = \x y -> let g = (#,#) @… x in case g y of w { (# a, b #) -> I# b }: an
  ;; eta fun, known by its TYPE
  (nonrec
    (id
      (e "main" "Tuples" "ue")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "y" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (let
        (nonrec
          (id
            (l "g" 2)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
            lifted
            #f)
          (app
            (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
            (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
            (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
            (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
            (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
            (var (l "x" 0))))
        (case
          (app (var (l "g" 2)) (var (l "y" 1)))
          (id
            (l "w" 3)
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
            (tuple int int)
            #f)
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          ((alt
             (acon (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
             ((id (l "a" 4) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
              (id (l "b" 5) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
             (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (var (l "b" 5)))))))))

  ;; mkp = \x y -> P (# x, y #): the con's atoms flattened, y not forced
  (nonrec
    (id
      (e "main" "Tuples" "mkp")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "main" "Tuples" "P"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "main" "Tuples" "P"))
        (app
          (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
          (tyarg
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (var (l "x" 0))
          (var (l "x" 1))))))

  ;; getp = \p -> case p of w { P t -> case t of w2 { (# a, b #) -> b } }
  (nonrec
    (id
      (e "main" "Tuples" "getp")
      (arrow tt many
        (tcon (e "main" "Tuples" "P"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "p" 0) (tcon (e "main" "Tuples" "P")) lifted #f))
      (case
        (var (l "p" 0))
        (id (l "w" 1) (tcon (e "main" "Tuples" "P")) lifted #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt
           (acon (e "main" "Tuples" "P"))
           ((id
              (l "t" 2)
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
             (var (l "t" 2))
             (id
               (l "w" 3)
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
                ((id (l "a" 4) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
                 (id
                   (l "x" 5)
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                   lifted
                   #f))
                (var (l "x" 5)))))))))))
