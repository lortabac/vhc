;;; The source of tests/lower/unsupported.vcore: make gen-vcore-fixtures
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

  ;; fcap = \p ds s -> fcall capi dynamic p ds s. Unsupported in M2.
  (nonrec
    (id
      (e "main" "Foreign" "fcap")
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
        (fcall capi safe dynamic #f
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

  ;; fdynd = \p ds s -> fcall ccall dynamic p ds s, p a Double#: no address.
  ;; Unsupported in M2.
  (nonrec
    (id
      (e "main" "Foreign" "fdynd")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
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
      ((id (l "p" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")) double #f)
       (id (l "ds" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")) double #f)
       (id
         (l "s" 2)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "State#")
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
         zero
         #f))
      (app
        (fcall ccall safe dynamic #f
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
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

  ;; fval = \s -> fcall errno s: a foreign import of a value. Unsupported in M2.
  (nonrec
    (id
      (e "main" "Foreign" "fval")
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
          (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "State#")
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
      lifted
      #f)
    (lam
      ((id
         (l "s" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "State#")
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
         zero
         #f))
      (app
        (fcall ccall safe
          (static "errno" #f)
          #f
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
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "State#")
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))))
        (var (l "s" 0)))))

  ;; fwtv = \g -> g &<wrapper>, of TYPE forall a. a -> Int: a type var has
  ;; no C type. Unsupported in M2.
  (nonrec
    (id
      (e "main" "Foreign" "fwtv")
      (arrow tt many
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "g" 0)
         (arrow tt many
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app (var (l "g" 0)) (lit (label "zdmainzdForeignzdForeignzuwTv" isfunction)))))

  ;; fwlev: the same, of TYPE Levity -> Int: two cons, no box.
  (nonrec
    (id
      (e "main" "Foreign" "fwlev")
      (arrow tt many
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "g" 0)
         (arrow tt many
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app (var (l "g" 0)) (lit (label "zdmainzdForeignzdForeignzuwLev" isfunction)))))

  ;; fwprm: the same, of TYPE Int# -> Int: a prim, no box.
  (nonrec
    (id
      (e "main" "Foreign" "fwprm")
      (arrow tt many
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "g" 0)
         (arrow tt many
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app (var (l "g" 0)) (lit (label "zdmainzdForeignzdForeignzuwPrm" isfunction)))))

  ;; fwres: the same, of TYPE Int -> [Int]: the result has no C type.
  (nonrec
    (id
      (e "main" "Foreign" "fwres")
      (arrow tt many
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "g" 0)
         (arrow tt many
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app (var (l "g" 0)) (lit (label "zdmainzdForeignzdForeignzuwRes" isfunction)))))
  ;; xarg, xres and xname = \x -> x, of Int -> Int: the binders of the
  ;; three fexports below. Each diag goes at its binder's line.
  (nonrec
    (id
      (e "main" "Foreign" "xarg")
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
      (e "main" "Foreign" "xres")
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
      (e "main" "Foreign" "xname")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (var (l "x" 0))))
  ;; xarg: TYPE Levity -> Int, the arg has no C type. Unsupported in M2.
  (fexport (e "main" "Foreign" "xarg")
    (arrow tt many
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity"))
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
    "x_arg"
    ccall)
  ;; xres: TYPE Int -> [Int], the result has no C type. Unsupported in M2.
  (fexport (e "main" "Foreign" "xres")
    (arrow tt many
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
      (tcon (e "ghc-internal" "GHC.Internal.Types" "List")
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
    "x_res"
    ccall)
  ;; xname: the C name a.b is no C identifier. Unsupported in M2.
  (fexport (e "main" "Foreign" "xname")
    (arrow tt many
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
    "a.b"
    capi)
  (fwrapper "zdmainzdForeignzdForeignzuwTv"
    (forall (tybndr (l "a" 0)
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
      specified
      (arrow tt many (tv (l "a" 0))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
    ccall)
  (fwrapper "zdmainzdForeignzdForeignzuwLev"
    (arrow tt many
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity"))
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
    ccall)
  (fwrapper "zdmainzdForeignzdForeignzuwPrm"
    (arrow tt many
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
    ccall)
  (fwrapper "zdmainzdForeignzdForeignzuwRes"
    (arrow tt many
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
      (tcon (e "ghc-internal" "GHC.Internal.Types" "List")
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
    ccall))
