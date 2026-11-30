;;; The source of tests/lower/bindings.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
'((vhc-core 2)
  (header "main" "Bindings"
    (flags 1 () ())
    ((dep "ghc-internal" "GHC.Internal.Base"))
    ()
    #t)
  (data
    (e "main" "Bindings" "T")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Bindings" "A")
       1
       ()
       ()
       ()
       (tcon (e "main" "Bindings" "T"))
       (e "main" "Bindings" "A")
       ()
       #f)
     (con
       (e "main" "Bindings" "B")
       2
       ()
       ()
       ((field one
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          lifted
          (srcbang unpnone strnone)
          lazy
          #f))
       (tcon (e "main" "Bindings" "T"))
       (e "main" "Bindings" "B")
       ((reparg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
       #f)
     (con
       (e "main" "Bindings" "P")
       3
       ()
       ()
       ((field one
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          lifted
          (srcbang unpnone strstrict)
          strict
          #f)
        (field one
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          lifted
          (srcbang unpnone strnone)
          lazy
          #f))
       (tcon (e "main" "Bindings" "T"))
       (e "main" "Bindings" "P")
       ((reparg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #t)
        (reparg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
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
  (nonrec
    (id
      (e "main" "Bindings" "two")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
       (id (l "y" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (var (l "x" 0))))
  (nonrec
    (id
      (e "main" "Bindings" "mk")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (lit (num int 1))))

  ;; alias: \x -> let y = x in y
  (nonrec
    (id
      (e "main" "Bindings" "alias")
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
          (var (l "x" 0)))
        (var (l "y" 1)))))

  ;; unlEval: \x -> let (n :: Int#) = mk x in I# n
  (nonrec
    (id
      (e "main" "Bindings" "unlEval")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id (l "n" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
          (app (var (e "main" "Bindings" "mk")) (var (l "x" 0))))
        (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (var (l "n" 1))))))

  ;; aliasFun: \x -> let g = two in g x x: still a call
  (nonrec
    (id
      (e "main" "Bindings" "aliasFun")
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
            (l "g" 1)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
            lifted
            #f)
          (var (e "main" "Bindings" "two")))
        (app (var (l "g" 1)) (var (l "x" 0)) (var (l "x" 0))))))

  ;; aliasPap: \x -> let g = two in let h = g x in h: still a pap
  (nonrec
    (id
      (e "main" "Bindings" "aliasPap")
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
            (l "g" 1)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
            lifted
            #f)
          (var (e "main" "Bindings" "two")))
        (let
          (nonrec
            (id
              (l "h" 2)
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              lifted
              #f)
            (app (var (l "g" 1)) (var (l "x" 0))))
          (var (l "h" 2))))))

  ;; letFun: \x -> let f = \y -> y in f x
  (nonrec
    (id
      (e "main" "Bindings" "letFun")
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
        (app (var (l "f" 1)) (var (l "x" 0))))))

  ;; letCon: \x -> let c = B x in c
  (nonrec
    (id
      (e "main" "Bindings" "letCon")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "main" "Bindings" "T")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id (l "c" 1) (tcon (e "main" "Bindings" "T")) lifted #f)
          (app (var (e "main" "Bindings" "B")) (var (l "x" 0))))
        (var (l "c" 1)))))

  ;; letFloat: \x -> let c = P (I# 1#) x in c: the float goes outside
  (nonrec
    (id
      (e "main" "Bindings" "letFloat")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "main" "Bindings" "T")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id (l "c" 1) (tcon (e "main" "Bindings" "T")) lifted #f)
          (app
            (var (e "main" "Bindings" "P"))
            (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 1)))
            (var (l "x" 0))))
        (var (l "c" 1)))))

  ;; letStrict: \x y -> let c = P x y in c: a thunk
  (nonrec
    (id
      (e "main" "Bindings" "letStrict")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "main" "Bindings" "T"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
       (id (l "y" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id (l "c" 2) (tcon (e "main" "Bindings" "T")) lifted #f)
          (app (var (e "main" "Bindings" "P")) (var (l "x" 0)) (var (l "y" 1))))
        (var (l "c" 2)))))

  ;; letPap: \x -> let p = two x in p
  (nonrec
    (id
      (e "main" "Bindings" "letPap")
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
            (l "p" 1)
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            lifted
            #f)
          (app (var (e "main" "Bindings" "two")) (var (l "x" 0))))
        (var (l "p" 1)))))

  ;; letThunk: \x -> let t = two x x in t
  (nonrec
    (id
      (e "main" "Bindings" "letThunk")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id (l "t" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
          (app (var (e "main" "Bindings" "two")) (var (l "x" 0)) (var (l "x" 0))))
        (var (l "t" 1)))))

  ;; letArg: \x -> two (let y = x in y) x: a let as an arg
  (nonrec
    (id
      (e "main" "Bindings" "letArg")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "main" "Bindings" "two"))
        (let
          (nonrec
            (id (l "y" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
            (var (l "x" 0)))
          (var (l "y" 1)))
        (var (l "x" 0)))))

  ;; box: \(n :: Int#) -> I# n
  (nonrec
    (id
      (e "main" "Bindings" "box")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "n" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (var (l "n" 0)))))

  ;; letOver: \x -> let f = \(g :: Int# -> Int) -> g in f box ((\z -> 1#) x):
  ;; the extra arg's rep comes from f's TYPE
  (nonrec
    (id
      (e "main" "Bindings" "letOver")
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
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
            lifted
            #f)
          (lam
            ((id
               (l "g" 2)
               (arrow tt many
                 (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
               lifted
               #f))
            (var (l "g" 2))))
        (app
          (var (l "f" 1))
          (var (e "main" "Bindings" "box"))
          (app
            (lam
              ((id (l "z" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
              (lit (num int 1)))
            (var (l "x" 0)))))))

  ;; caf: two (I# 1#) (I# 1#), a CAF
  (nonrec
    (id
      (e "main" "Bindings" "caf")
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
      lifted
      #f)
    (app
      (var (e "main" "Bindings" "two"))
      (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 1)))
      (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 1)))))

  ;; useCaf: \u -> caf: an own CAF in tail position is forced
  (nonrec
    (id
      (e "main" "Bindings" "useCaf")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "u" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (var (e "main" "Bindings" "caf"))))

  ;; sFwd: P sI caf: a strict field of a static top later in the file
  (nonrec
    (id (e "main" "Bindings" "sFwd") (tcon (e "main" "Bindings" "T")) lifted #f)
    (app
      (var (e "main" "Bindings" "P"))
      (var (e "main" "Bindings" "sI"))
      (var (e "main" "Bindings" "caf"))))

  ;; sI: I# 1#
  (nonrec
    (id
      (e "main" "Bindings" "sI")
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
      lifted
      #f)
    (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 1))))

  ;; sA: A
  (nonrec
    (id (e "main" "Bindings" "sA") (tcon (e "main" "Bindings" "T")) lifted #f)
    (var (e "main" "Bindings" "A")))

  ;; sB: B caf: a lazy field takes a CAF
  (nonrec
    (id (e "main" "Bindings" "sB") (tcon (e "main" "Bindings" "T")) lifted #f)
    (app (var (e "main" "Bindings" "B")) (var (e "main" "Bindings" "caf"))))

  ;; sCaf: P caf caf: a CAF in a strict field, so a thunk
  (nonrec
    (id (e "main" "Bindings" "sCaf") (tcon (e "main" "Bindings" "T")) lifted #f)
    (app
      (var (e "main" "Bindings" "P"))
      (var (e "main" "Bindings" "caf"))
      (var (e "main" "Bindings" "caf"))))

  ;; sNull: B A: a con arg needs a binding, so a thunk
  (nonrec
    (id (e "main" "Bindings" "sNull") (tcon (e "main" "Bindings" "T")) lifted #f)
    (app (var (e "main" "Bindings" "B")) (var (e "main" "Bindings" "A"))))

  ;; sPap: two caf
  (nonrec
    (id
      (e "main" "Bindings" "sPap")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (app (var (e "main" "Bindings" "two")) (var (e "main" "Bindings" "caf"))))

  ;; useS: \u -> sFwd: a static top is evaluated
  (nonrec
    (id
      (e "main" "Bindings" "useS")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "main" "Bindings" "T")))
      lifted
      #f)
    (lam
      ((id (l "u" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (var (e "main" "Bindings" "sFwd")))))
