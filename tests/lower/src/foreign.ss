;;; The source of tests/lower/foreign.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
'((vhc-core 2)
  (header "main" "Foreign" (flags 1 () ()) ((dep "ghc-internal" "GHC.Internal.Base")) () #t)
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
      (e "ghc-internal" "GHC.Internal.Prim" "StablePtr#")
      ((tcb (tybndr (l "l" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity")))
         (named inferred))
       (tcb
         (tybndr
           (l "a" 1)
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "BoxedRep") (tv (l "l" 0)))))
         anon))
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep")))))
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

  ;; fsin = \ds -> fcall sin ds: under-applied, as GHC's $wccall
  (nonrec
    (id
      (e "main" "Foreign" "fsin")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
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
            (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "State#")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")))))
      lifted
      #f)
    (lam
      ((id (l "ds" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")) double #f))
      (app
        (fcall ccall unsafe
          (static "sin" #t)
          #f
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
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
                (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                (tcon
                  (e "ghc-internal" "GHC.Internal.Prim" "State#")
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))))
        (var (l "ds" 0)))))

  ;; fcos = \ds s -> fcall safe cos ds s: the op keeps safe
  (nonrec
    (id
      (e "main" "Foreign" "fcos")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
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
            (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "State#")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")))))
      lifted
      #f)
    (lam
      ((id (l "ds" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")) double #f)
       (id
         (l "s" 1)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "State#")
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
         zero
         #f))
      (app
        (fcall ccall safe
          (static "cos" #t)
          #f
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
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
                (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                (tcon
                  (e "ghc-internal" "GHC.Internal.Prim" "State#")
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))))
        (var (l "ds" 0))
        (var (l "s" 1)))))

  ;; fdyn = \p ds -> fcall safe dynamic p ds: under-applied, as GHC's
  ;; $wccall, the address first
  (nonrec
    (id
      (e "main" "Foreign" "fdyn")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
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
              (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "State#")
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))))
      lifted
      #f)
    (lam
      ((id (l "p" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")) addr #f)
       (id (l "ds" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")) double #f))
      (app
        (fcall ccall safe dynamic #f
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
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
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                  (tcon
                    (e "ghc-internal" "GHC.Internal.Prim" "State#")
                    (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")))))))
        (var (l "p" 0))
        (var (l "ds" 1)))))

  ;; fdynu = \p ds s -> fcall unsafe dynamic p ds s: fully applied, p the C
  ;; function's address
  (nonrec
    (id
      (e "main" "Foreign" "fdynu")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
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
              (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "State#")
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))))
      lifted
      #f)
    (lam
      ((id (l "p" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")) addr #f)
       (id (l "ds" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")) double #f)
       (id
         (l "s" 2)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "State#")
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
         zero
         #f))
      (app
        (fcall ccall unsafe dynamic #f
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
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
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
                  (tcon
                    (e "ghc-internal" "GHC.Internal.Prim" "State#")
                    (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")))))))
        (var (l "p" 0))
        (var (l "ds" 1))
        (var (l "s" 2)))))

  ;; fpan = \a s -> fcall primcall stg_paniczh a s
  (nonrec
    (id
      (e "main" "Foreign" "fpan")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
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
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#")))))
      lifted
      #f)
    (lam
      ((id (l "a" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")) addr #f)
       (id
         (l "s" 1)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "State#")
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
         zero
         #f))
      (app
        (fcall primcall safe
          (static "stg_paniczh" #t)
          #f
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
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
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))))))
        (var (l "a" 0))
        (var (l "s" 1)))))

  ;; fprc = \x -> fcall primcall stg_vhcProbe x: any static primcall
  (nonrec
    (id
      (e "main" "Foreign" "fprc")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (app
        (fcall primcall safe
          (static "stg_vhcProbe" #t)
          #f
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
        (var (l "x" 0)))))

  ;; fwrp = \sp s -> fcall unsafe createAdjustor sp &<wrapper> "L"# s: a
  ;; foreign import wrapper's call, as GHC's binding makes it. The
  ;; label is a str of the wrapper's signature, "pure int > int",
  ;; interned before "L" (Core order).
  (nonrec
    (id
      (e "main" "Foreign" "fwrp")
      (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "StablePtr#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
          (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
          (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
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
            (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep"))
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "State#")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")))))))
      lifted
      #f)
    (lam
      ((id
         (l "sp" 0)
         (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "StablePtr#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
         addr
         #f)
       (id
         (l "s" 1)
         (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "State#")
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
         zero
         #f))
      (app
        (fcall ccall unsafe (static "createAdjustor" #t) #f
          (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "StablePtr#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
          (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
          (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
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
            (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep"))
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "State#")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))))))))
        (var (l "sp" 0))
        (lit (label "zdmainzdForeignzdForeignzumkCb" isfunction))
        (lit (string #vu8(76)))
        (var (l "s" 1)))))
  (fwrapper "zdmainzdForeignzdForeignzumkCb"
    (arrow tt many
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
    ccall))
