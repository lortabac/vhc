;;; The source of tests/lower/letrec.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
'((vhc-core 2)
  (header "main" "Letrec" (flags 1 () ()) ((dep "ghc-internal" "GHC.Internal.Base")) () #t)
  (data
    (e "main" "Letrec" "W")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Letrec" "W")
       1
       ()
       ()
       ((field many
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "List")
            (tcon (e "main" "Letrec" "W")))
          lifted
          (srcbang unpnone strstrict)
          strict
          #f))
       (tcon (e "main" "Letrec" "W"))
       (e "main" "Letrec" "W")
       ((reparg
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "List")
            (tcon (e "main" "Letrec" "W")))
          lifted
          #t))
       #f)))
  (data
    (e "main" "Letrec" "R")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Letrec" "R")
       1
       ()
       ()
       ((field many
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "main" "Letrec" "R")))
          (tuple int lifted)
          (srcbang unpnone strnone)
          lazy
          #f)
        (field many (tcon (e "main" "Letrec" "R")) lifted (srcbang unpnone strnone) lazy #f))
       (tcon (e "main" "Letrec" "R"))
       (e "main" "Letrec" "R")
       ((reparg
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "main" "Letrec" "R")))
          (tuple int lifted)
          #f)
        (reparg (tcon (e "main" "Letrec" "R")) lifted #f))
       #f)))
  (data
    (e "main" "Letrec" "Q")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Letrec" "Q")
       1
       ()
       ()
       ((field many
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (sum word lifted)
          (srcbang unpnone strnone)
          lazy
          #f)
        (field many (tcon (e "main" "Letrec" "Q")) lifted (srcbang unpnone strnone) lazy #f))
       (tcon (e "main" "Letrec" "Q"))
       (e "main" "Letrec" "Q")
       ((reparg
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (sum word lifted)
          #f)
        (reparg (tcon (e "main" "Letrec" "Q")) lifted #f))
       #f)))
  (data
    (e "main" "Letrec" "V")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Letrec" "V")
       1
       ()
       ()
       ((field many
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          lifted
          (srcbang unpnone strstrict)
          strict
          #f)
        (field many (tcon (e "main" "Letrec" "V")) lifted (srcbang unpnone strnone) lazy #f))
       (tcon (e "main" "Letrec" "V"))
       (e "main" "Letrec" "V")
       ((reparg
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          lifted
          #t)
        (reparg (tcon (e "main" "Letrec" "V")) lifted #f))
       #f)))
  (extid
    (e "ghc-internal" "GHC.Internal.Base" "id")
    (forall
      (tybndr
        (l "a" 0)
        (tcon
          (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
      specified
      (arrow tt many (tv (l "a" 0)) (tv (l "a" 0))))
    lifted
    vanilla)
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
  (extid
    (e "ghc-internal" "GHC.Internal.Types" "[]")
    (forall
      (tybndr
        (l "a" 0)
        (tcon
          (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
      specified
      (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tv (l "a" 0))))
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
      (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted"))))))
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
  (nonrec
    (id
      (e "main" "Letrec" "loop")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id
              (l "go" 1)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (lam
              ((id (l "n" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
              (app (var (l "go" 1)) (var (l "n" 2))))))
        (app (var (l "go" 1)) (var (l "x" 0))))))
  (nonrec
    (id
      (e "main" "Letrec" "mutual")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id
              (l "f" 1)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (lam
              ((id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
              (app (var (l "g" 3)) (var (l "y" 2)))))
          (def
            (id
              (l "g" 3)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (lam
              ((id (l "z" 4) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
              (app (var (l "f" 1)) (var (l "z" 4))))))
        (app (var (l "f" 1)) (var (l "x" 0))))))
  (nonrec
    (id
      (e "main" "Letrec" "recPap")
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
        (rec
          (def
            (id
              (l "h" 1)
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
              (app (var (l "h" 1)) (var (l "y" 2)) (var (l "z" 3))))))
        (app (var (l "h" 1)) (var (l "x" 0))))))
  (nonrec
    (id
      (e "main" "Letrec" "recVal")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "u" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id
              (l "go" 1)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (lam
              ((id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
              (var (l "y" 2)))))
        (var (l "go" 1)))))

  ;; idI = \y -> y
  (nonrec
    (id
      (e "main" "Letrec" "idI")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "y" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (var (l "y" 0))))

  ;; cyc = \x -> let rec xs = I# 1# : xs in xs
  (nonrec
    (id
      (e "main" "Letrec" "cyc")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id
              (l "xs" 1)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "List")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (app
              (var (e "ghc-internal" "GHC.Internal.Types" ":"))
              (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 1)))
              (var (l "xs" 1)))))
        (var (l "xs" 1)))))

  ;; mutT = \x -> let rec a = idI b; b = idI a in a: two thunks
  (nonrec
    (id
      (e "main" "Letrec" "mutT")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id (l "a" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
            (app (var (e "main" "Letrec" "idI")) (var (l "b" 2))))
          (def
            (id (l "b" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
            (app (var (e "main" "Letrec" "idI")) (var (l "a" 1)))))
        (var (l "a" 1)))))

  ;; mix = \x -> let rec ys = t : ys; t = g x; g = \z -> t in ys: a con, a
  ;; thunk and a fun
  (nonrec
    (id
      (e "main" "Letrec" "mix")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id
              (l "ys" 1)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "List")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (app
              (var (e "ghc-internal" "GHC.Internal.Types" ":"))
              (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              (var (l "t" 2))
              (var (l "ys" 1))))
          (def
            (id (l "t" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
            (app (var (l "g" 3)) (var (l "x" 0))))
          (def
            (id
              (l "g" 3)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (lam
              ((id (l "z" 4) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
              (var (l "t" 2)))))
        (var (l "ys" 1)))))

  ;; ra = \x -> let rec a = b; b = x : a in a: a rec alias
  (nonrec
    (id
      (e "main" "Letrec" "ra")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id
              (l "a" 1)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "List")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (var (l "b" 2)))
          (def
            (id
              (l "b" 2)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "List")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (app
              (var (e "ghc-internal" "GHC.Internal.Types" ":"))
              (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              (var (l "x" 0))
              (var (l "a" 1)))))
        (var (l "a" 1)))))

  ;; self = \x -> let rec s = s in s
  (nonrec
    (id
      (e "main" "Letrec" "self")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id (l "s" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
            (var (l "s" 1))))
        (var (l "s" 1)))))

  ;; inc1 = \y -> let rec xs = I# (y +# 1#) : xs in let n = I# (y +# 1#) in n : xs:
  ;; a thunk float, no eval; the body's let is a value with an eval float
  (nonrec
    (id
      (e "main" "Letrec" "inc1")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "y" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (let
        (rec
          (def
            (id
              (l "xs" 1)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "List")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (app
              (var (e "ghc-internal" "GHC.Internal.Types" ":"))
              (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              (app
                (var (e "ghc-internal" "GHC.Internal.Types" "I#"))
                (app
                  (var (e "ghc-internal" "GHC.Internal.Prim" "+#"))
                  (var (l "y" 0))
                  (lit (num int 1))))
              (var (l "xs" 1)))))
        (let
          (nonrec
            (id (l "n" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
            (app
              (var (e "ghc-internal" "GHC.Internal.Types" "I#"))
              (app
                (var (e "ghc-internal" "GHC.Internal.Prim" "+#"))
                (var (l "y" 0))
                (lit (num int 1)))))
          (app
            (var (e "ghc-internal" "GHC.Internal.Types" ":"))
            (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            (var (l "n" 2))
            (var (l "xs" 1)))))))

  ;; lamv = \y -> let rec fs = (\z -> let w = I# (y +# 1#) in w) : fs in fs:
  ;; the lambda's let is a value with an eval float (no leak)
  (nonrec
    (id
      (e "main" "Letrec" "lamv")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
      lifted
      #f)
    (lam
      ((id (l "y" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (let
        (rec
          (def
            (id
              (l "fs" 1)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "List")
                (arrow tt many
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
              lifted
              #f)
            (app
              (var (e "ghc-internal" "GHC.Internal.Types" ":"))
              (tyarg
                (arrow tt many
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
              (lam
                ((id
                   (l "z" 2)
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                   lifted
                   #f))
                (let
                  (nonrec
                    (id
                      (l "w" 3)
                      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                      lifted
                      #f)
                    (app
                      (var (e "ghc-internal" "GHC.Internal.Types" "I#"))
                      (app
                        (var (e "ghc-internal" "GHC.Internal.Prim" "+#"))
                        (var (l "y" 0))
                        (lit (num int 1)))))
                  (var (l "w" 3))))
              (var (l "fs" 1)))))
        (var (l "fs" 1)))))

  ;; st = \x -> let rec ws = w : ws; w = W ws in w: a strict field of a
  ;; group con, so w is a thunk
  (nonrec
    (id
      (e "main" "Letrec" "st")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "main" "Letrec" "W")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id
              (l "ws" 1)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "List")
                (tcon (e "main" "Letrec" "W")))
              lifted
              #f)
            (app
              (var (e "ghc-internal" "GHC.Internal.Types" ":"))
              (tyarg (tcon (e "main" "Letrec" "W")))
              (var (l "w" 2))
              (var (l "ws" 1))))
          (def
            (id (l "w" 2) (tcon (e "main" "Letrec" "W")) lifted #f)
            (app (var (e "main" "Letrec" "W")) (var (l "ws" 1)))))
        (var (l "w" 2)))))

  ;; nst = \x -> let rec ws = W ws : ws in ws: the inner W is a thunk float
  (nonrec
    (id
      (e "main" "Letrec" "nst")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tcon (e "main" "Letrec" "W"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id
              (l "ws" 1)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "List")
                (tcon (e "main" "Letrec" "W")))
              lifted
              #f)
            (app
              (var (e "ghc-internal" "GHC.Internal.Types" ":"))
              (tyarg (tcon (e "main" "Letrec" "W")))
              (app (var (e "main" "Letrec" "W")) (var (l "ws" 1)))
              (var (l "ws" 1)))))
        (var (l "ws" 1)))))

  ;; esc = \x -> let rec h = \z -> h z; ps = h : ps in ps: h escapes
  (nonrec
    (id
      (e "main" "Letrec" "esc")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id
              (l "h" 1)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (lam
              ((id (l "z" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
              (app (var (l "h" 1)) (var (l "z" 2)))))
          (def
            (id
              (l "ps" 3)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "List")
                (arrow tt many
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
              lifted
              #f)
            (app
              (var (e "ghc-internal" "GHC.Internal.Types" ":"))
              (tyarg
                (arrow tt many
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
              (var (l "h" 1))
              (var (l "ps" 3)))))
        (var (l "ps" 3)))))

  ;; From the T06c review's probes (gen.py, gen2.py).
  ;; g2 = \a b -> a
  (nonrec
    (id
      (e "main" "Letrec" "g2")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "a" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
       (id (l "b" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (var (l "a" 0))))

  ;; nest: a group inside a thunk def
  (nonrec
    (id
      (e "main" "Letrec" "nest")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id
              (l "xs" 1)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "List")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (app
              (var (e "ghc-internal" "GHC.Internal.Types" ":"))
              (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 1)))
              (var (l "t" 2))))
          (def
            (id
              (l "t" 2)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "List")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (let
              (rec
                (def
                  (id
                    (l "ys" 3)
                    (tcon
                      (e "ghc-internal" "GHC.Internal.Types" "List")
                      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
                    lifted
                    #f)
                  (app
                    (var (e "ghc-internal" "GHC.Internal.Types" ":"))
                    (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
                    (var (l "x" 0))
                    (var (l "ys" 3)))))
              (var (l "ys" 3)))))
        (var (l "xs" 1)))))

  ;; nestf: a group inside a lambda inside a value def
  (nonrec
    (id
      (e "main" "Letrec" "nestf")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "List")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id
              (l "fs" 1)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "List")
                (arrow tt many
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                  (tcon
                    (e "ghc-internal" "GHC.Internal.Types" "List")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
              lifted
              #f)
            (app
              (var (e "ghc-internal" "GHC.Internal.Types" ":"))
              (tyarg
                (arrow tt many
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                  (tcon
                    (e "ghc-internal" "GHC.Internal.Types" "List")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
              (lam
                ((id
                   (l "z" 2)
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                   lifted
                   #f))
                (let
                  (rec
                    (def
                      (id
                        (l "ys" 3)
                        (tcon
                          (e "ghc-internal" "GHC.Internal.Types" "List")
                          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
                        lifted
                        #f)
                      (app
                        (var (e "ghc-internal" "GHC.Internal.Types" ":"))
                        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
                        (var (l "z" 2))
                        (var (l "ys" 3)))))
                  (var (l "ys" 3))))
              (var (l "fs" 1)))))
        (var (l "fs" 1)))))

  ;; nestw: an inner value with an outer value in a strict field
  (nonrec
    (id
      (e "main" "Letrec" "nestw")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tcon (e "main" "Letrec" "W"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id
              (l "ws" 1)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "List")
                (tcon (e "main" "Letrec" "W")))
              lifted
              #f)
            (app
              (var (e "ghc-internal" "GHC.Internal.Types" ":"))
              (tyarg (tcon (e "main" "Letrec" "W")))
              (var (l "t" 2))
              (var (l "ws" 1))))
          (def
            (id (l "t" 2) (tcon (e "main" "Letrec" "W")) lifted #f)
            (let
              (rec
                (def
                  (id (l "u" 3) (tcon (e "main" "Letrec" "W")) lifted #f)
                  (app (var (e "main" "Letrec" "W")) (var (l "ws" 1)))))
              (var (l "u" 3)))))
        (var (l "ws" 1)))))

  ;; tupv: a tuple var arg, a value
  (nonrec
    (id
      (e "main" "Letrec" "tupv")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "main" "Letrec" "R")))
        (tcon (e "main" "Letrec" "R")))
      lifted
      #f)
    (lam
      ((id
         (l "p" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
           (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
           (tcon (e "main" "Letrec" "R")))
         (tuple int lifted)
         #f))
      (let
        (rec
          (def
            (id (l "r" 1) (tcon (e "main" "Letrec" "R")) lifted #f)
            (app (var (e "main" "Letrec" "R")) (var (l "p" 0)) (var (l "r" 1)))))
        (var (l "r" 1)))))

  ;; tupa: a tuple worker arg, a thunk
  (nonrec
    (id
      (e "main" "Letrec" "tupa")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon (e "main" "Letrec" "R")))
      lifted
      #f)
    (lam
      ((id (l "y" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (let
        (rec
          (def
            (id (l "r" 1) (tcon (e "main" "Letrec" "R")) lifted #f)
            (app
              (var (e "main" "Letrec" "R"))
              (app
                (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
                (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
                (tyarg
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                    (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
                (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
                (tyarg (tcon (e "main" "Letrec" "R")))
                (var (l "y" 0))
                (var (l "r" 1)))
              (var (l "r" 1)))))
        (var (l "r" 1)))))

  ;; sumv: a sum var arg, a value
  (nonrec
    (id
      (e "main" "Letrec" "sumv")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "main" "Letrec" "Q")))
      lifted
      #f)
    (lam
      ((id
         (l "s" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         (sum word lifted)
         #f))
      (let
        (rec
          (def
            (id (l "q" 1) (tcon (e "main" "Letrec" "Q")) lifted #f)
            (app (var (e "main" "Letrec" "Q")) (var (l "s" 0)) (var (l "q" 1)))))
        (var (l "q" 1)))))

  ;; suma: a sum worker arg, a thunk
  (nonrec
    (id
      (e "main" "Letrec" "suma")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "main" "Letrec" "Q")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id (l "q" 1) (tcon (e "main" "Letrec" "Q")) lifted #f)
            (app
              (var (e "main" "Letrec" "Q"))
              (app
                (var (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
                (tyarg
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                    (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
                (tyarg
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                    (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
                (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
                (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
                (var (l "x" 0)))
              (var (l "q" 1)))))
        (var (l "q" 1)))))

  ;; papv: a pap value of a top with a thunk float, and a con
  (nonrec
    (id
      (e "main" "Letrec" "papv")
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
        (rec
          (def
            (id
              (l "p" 1)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (app
              (var (e "main" "Letrec" "g2"))
              (app (var (e "main" "Letrec" "g2")) (var (l "x" 0)) (var (l "x" 0)))))
          (def
            (id
              (l "xs" 2)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "List")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (app
              (var (e "ghc-internal" "GHC.Internal.Types" ":"))
              (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              (app (var (l "p" 1)) (var (l "x" 0)))
              (var (l "xs" 2)))))
        (var (l "p" 1)))))

  ;; papg: a pap of a group fun
  (nonrec
    (id
      (e "main" "Letrec" "papg")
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
        (rec
          (def
            (id
              (l "p" 1)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (app (var (l "h" 2)) (var (l "x" 0))))
          (def
            (id
              (l "h" 2)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (arrow tt many
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
              lifted
              #f)
            (lam
              ((id (l "a" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
               (id (l "b" 4) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
              (app (var (l "p" 1)) (var (l "b" 4))))))
        (var (l "p" 1)))))

  ;; sfl: ws = W (W [] : ws) : ws, strict fields of earlier floats
  (nonrec
    (id
      (e "main" "Letrec" "sfl")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tcon (e "main" "Letrec" "W"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id
              (l "ws" 1)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "List")
                (tcon (e "main" "Letrec" "W")))
              lifted
              #f)
            (app
              (var (e "ghc-internal" "GHC.Internal.Types" ":"))
              (tyarg (tcon (e "main" "Letrec" "W")))
              (app
                (var (e "main" "Letrec" "W"))
                (app
                  (var (e "ghc-internal" "GHC.Internal.Types" ":"))
                  (tyarg (tcon (e "main" "Letrec" "W")))
                  (app
                    (var (e "main" "Letrec" "W"))
                    (app
                      (var (e "ghc-internal" "GHC.Internal.Types" "[]"))
                      (tyarg (tcon (e "main" "Letrec" "W")))))
                  (var (l "ws" 1))))
              (var (l "ws" 1)))))
        (var (l "ws" 1)))))

  ;; sfun2: vv = V f vv; f = \z -> f z, a later group fun in a strict field
  (nonrec
    (id
      (e "main" "Letrec" "sfun2")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "main" "Letrec" "V")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (rec
          (def
            (id (l "vv" 1) (tcon (e "main" "Letrec" "V")) lifted #f)
            (app (var (e "main" "Letrec" "V")) (var (l "f" 2)) (var (l "vv" 1))))
          (def
            (id
              (l "f" 2)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (lam
              ((id (l "z" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
              (app (var (l "f" 2)) (var (l "z" 3))))))
        (var (l "vv" 1))))))
