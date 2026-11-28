;;; The source of tests/lower/gadt.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
'((vhc-core 2)
  (header "main" "Gadt" (flags 1 () ()) ((dep "ghc-internal" "GHC.Internal.Base")) () #t)

  ;; data G a where GI :: (a ~# Int) => Int -> G a; GA :: a -> G a
  (data
    (e "main" "Gadt" "G")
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
       (e "main" "Gadt" "GI")
       1
       ()
       ((tcon
          (e "ghc-internal" "GHC.Internal.Prim" "~#")
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tv (l "a" 0))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
       ((field one
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          lifted
          (srcbang unpnone strnone)
          lazy
          #f))
       (tcon (e "main" "Gadt" "G") (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
       (e "main" "Gadt" "GI")
       ((reparg
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "~#")
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
            (tv (l "a" 0))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          zero
          #f)
        (reparg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
       #f)
     (con
       (e "main" "Gadt" "GA")
       2
       ()
       ()
       ((field one (tv (l "a" 0)) lifted (srcbang unpnone strnone) lazy #f))
       (tcon (e "main" "Gadt" "G") (tv (l "a" 0)))
       (e "main" "Gadt" "GA")
       ((reparg (tv (l "a" 0)) lifted #f))
       #f)))

  ;; data X where MkX :: forall (c :: Int ~# Int). Int -> X: a cobndr
  ;; among the existentials
  (data
    (e "main" "Gadt" "X")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Gadt" "MkX")
       1
       ((cobndr
          (l "c" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "~#")
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
       ()
       ((field one
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          lifted
          (srcbang unpnone strnone)
          lazy
          #f))
       (tcon (e "main" "Gadt" "X"))
       (e "main" "Gadt" "MkX")
       ((reparg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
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
    (e "ghc-internal" "GHC.Internal.Types" "I#")
    (arrow tt one
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
    lifted
    worker)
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
      (e "ghc-internal" "GHC.Internal.Prim" "~#")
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

  ;; gi: \@a (g :: G a) d -> case g of w { GI co n -> n; GA y -> d }
  (nonrec
    (id
      (e "main" "Gadt" "gi")
      (forall
        (tybndr
          (l "a" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow tt many
          (tcon (e "main" "Gadt" "G") (tv (l "a" 0)))
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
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
       (id (l "g" 2) (tcon (e "main" "Gadt" "G") (tv (l "a" 1))) lifted #f)
       (id (l "d" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (case
        (var (l "g" 2))
        (id (l "w" 4) (tcon (e "main" "Gadt" "G") (tv (l "a" 1))) lifted #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt
           (acon (e "main" "Gadt" "GI"))
           ((cobndr
              (l "co" 5)
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "~#")
                (tcon
                  (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                    (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
                (tcon
                  (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                    (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
                (tv (l "a" 1))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
            (id (l "n" 6) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
           (var (l "n" 6)))
         (alt
           (acon (e "main" "Gadt" "GA"))
           ((id (l "y" 7) (tv (l "a" 1)) lifted #f))
           (var (l "d" 3)))))))

  ;; mkX: \x -> case x of w { MkX c n -> n }: c is no IR binder
  (nonrec
    (id
      (e "main" "Gadt" "mkX")
      (arrow tt many
        (tcon (e "main" "Gadt" "X"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "main" "Gadt" "X")) lifted #f))
      (case
        (var (l "x" 0))
        (id (l "w" 1) (tcon (e "main" "Gadt" "X")) lifted #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt
           (acon (e "main" "Gadt" "MkX"))
           ((cobndr
              (l "c" 2)
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "~#")
                (tcon
                  (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                    (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
                (tcon
                  (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                    (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
            (id (l "n" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
           (var (l "n" 3)))))))

  ;; buildX: \x -> MkX <Int ~ Int> x: the coarg of c fills no field
  (nonrec
    (id
      (e "main" "Gadt" "buildX")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "main" "Gadt" "X")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "main" "Gadt" "MkX"))
        (coarg
          (co nominal
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
        (var (l "x" 0)))))

  ;; one: I# 1#
  (nonrec
    (id
      (e "main" "Gadt" "one")
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
      lifted
      #f)
    (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 1))))

  ;; sX: MkX <Int ~ Int> one: a static con
  (nonrec
    (id (e "main" "Gadt" "sX") (tcon (e "main" "Gadt" "X")) lifted #f)
    (app
      (var (e "main" "Gadt" "MkX"))
      (coarg
        (co nominal
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      (var (e "main" "Gadt" "one")))))
