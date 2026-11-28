;;; The source of tests/lower/strings.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
'((vhc-core 2)
  (header "main" "Strings"
    (flags 1 () ())
    ((dep "ghc-internal" "GHC.Internal.Base"))
    ((export nsvar (e "main" "Strings" "name")))
    #t)
  (extid
    (e "ghc-internal" "GHC.Internal.Bignum.Integer" "IP")
    (arrow tt one
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))
      (tcon (e "ghc-internal" "GHC.Internal.Bignum.Integer" "Integer")))
    lifted
    worker)
  (extid
    (e "ghc-internal" "GHC.Internal.CString" "unpackCString#")
    (arrow tt many
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
      (tcon
        (e "ghc-internal" "GHC.Internal.Types" "List")
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Char"))))
    lifted
    vanilla)
  (extid
    (e "ghc-internal" "GHC.Internal.Types" "D#")
    (arrow tt one
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Double")))
    lifted
    worker)
  (extid
    (e "ghc-internal" "GHC.Internal.Types" "F#")
    (arrow tt one
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Float#"))
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Float")))
    lifted
    worker)
  (extid
    (e "ghc-internal" "GHC.Internal.Types" "Module")
    (arrow tt one
      (tcon (e "ghc-internal" "GHC.Internal.Types" "TrName"))
      (arrow tt one
        (tcon (e "ghc-internal" "GHC.Internal.Types" "TrName"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Module"))))
    lifted
    worker)
  (extid
    (e "ghc-internal" "GHC.Internal.Types" "TrNameS")
    (arrow tt one
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
      (tcon (e "ghc-internal" "GHC.Internal.Types" "TrName")))
    lifted
    worker)
  (extdecl
    (data
      (e "ghc-internal" "GHC.Internal.Bignum.Integer" "Integer")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      ((con
         (e "ghc-internal" "GHC.Internal.Bignum.Integer" "IS")
         1
         ()
         ()
         ((field one
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            int
            (srcbang unpnone strnone)
            lazy
            #f))
         (tcon (e "ghc-internal" "GHC.Internal.Bignum.Integer" "Integer"))
         (e "ghc-internal" "GHC.Internal.Bignum.Integer" "IS")
         ((reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Bignum.Integer" "IP")
         2
         ()
         ()
         ((field one
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))
            unlifted
            (srcbang unpnone strnone)
            lazy
            #f))
         (tcon (e "ghc-internal" "GHC.Internal.Bignum.Integer" "Integer"))
         (e "ghc-internal" "GHC.Internal.Bignum.Integer" "IP")
         ((reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")) unlifted #f))
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Bignum.Integer" "IN")
         3
         ()
         ()
         ((field one
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))
            unlifted
            (srcbang unpnone strnone)
            lazy
            #f))
         (tcon (e "ghc-internal" "GHC.Internal.Bignum.Integer" "Integer"))
         (e "ghc-internal" "GHC.Internal.Bignum.Integer" "IN")
         ((reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")) unlifted #f))
         #f))))
  (extdecl
    (data
      (e "ghc-internal" "GHC.Internal.Types" "Char")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      ((con
         (e "ghc-internal" "GHC.Internal.Types" "C#")
         1
         ()
         ()
         ((field one
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Char#"))
            word
            (srcbang unpnone strnone)
            lazy
            #f))
         (tcon (e "ghc-internal" "GHC.Internal.Types" "Char"))
         (e "ghc-internal" "GHC.Internal.Types" "C#")
         ((reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Char#")) word #f))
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
      (e "ghc-internal" "GHC.Internal.Types" "Float")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      ((con
         (e "ghc-internal" "GHC.Internal.Types" "F#")
         1
         ()
         ()
         ((field one
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Float#"))
            float
            (srcbang unpnone strnone)
            lazy
            #f))
         (tcon (e "ghc-internal" "GHC.Internal.Types" "Float"))
         (e "ghc-internal" "GHC.Internal.Types" "F#")
         ((reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Float#")) float #f))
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
      (e "ghc-internal" "GHC.Internal.Types" "Module")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      ((con
         (e "ghc-internal" "GHC.Internal.Types" "Module")
         1
         ()
         ()
         ((field one
            (tcon (e "ghc-internal" "GHC.Internal.Types" "TrName"))
            lifted
            (srcbang unpnone strnone)
            lazy
            #f)
          (field one
            (tcon (e "ghc-internal" "GHC.Internal.Types" "TrName"))
            lifted
            (srcbang unpnone strnone)
            lazy
            #f))
         (tcon (e "ghc-internal" "GHC.Internal.Types" "Module"))
         (e "ghc-internal" "GHC.Internal.Types" "Module")
         ((reparg (tcon (e "ghc-internal" "GHC.Internal.Types" "TrName")) lifted #f)
          (reparg (tcon (e "ghc-internal" "GHC.Internal.Types" "TrName")) lifted #f))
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
      (e "ghc-internal" "GHC.Internal.Types" "TrName")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      ((con
         (e "ghc-internal" "GHC.Internal.Types" "TrNameS")
         1
         ()
         ()
         ((field one
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
            addr
            (srcbang unpnone strnone)
            lazy
            #f))
         (tcon (e "ghc-internal" "GHC.Internal.Types" "TrName"))
         (e "ghc-internal" "GHC.Internal.Types" "TrNameS")
         ((reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")) addr #f))
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Types" "TrNameD")
         2
         ()
         ()
         ((field one
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "List")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Char")))
            lifted
            (srcbang unpnone strnone)
            lazy
            #f))
         (tcon (e "ghc-internal" "GHC.Internal.Types" "TrName"))
         (e "ghc-internal" "GHC.Internal.Types" "TrNameD")
         ((reparg
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "List")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Char")))
            lifted
            #f))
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
      (e "ghc-internal" "GHC.Internal.Prim" "Char#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "WordRep")))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Prim" "Double#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep")))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Prim" "Float#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "FloatRep")))))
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

  ;; foo1 = \x -> unpackCString# "foo"#: the first string, index 0
  (nonrec
    (id
      (e "main" "Strings" "foo1")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Char"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.CString" "unpackCString#"))
        (lit (string #vu8(102 111 111))))))

  ;; foo2 = unpackCString# "foo"#: the same bytes, index 0
  (nonrec
    (id
      (e "main" "Strings" "foo2")
      (tcon
        (e "ghc-internal" "GHC.Internal.Types" "List")
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Char")))
      lifted
      #f)
    (app
      (var (e "ghc-internal" "GHC.Internal.CString" "unpackCString#"))
      (lit (string #vu8(102 111 111)))))

  ;; bar = unpackCString# "bar"#: index 1
  (nonrec
    (id
      (e "main" "Strings" "bar")
      (tcon
        (e "ghc-internal" "GHC.Internal.Types" "List")
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Char")))
      lifted
      #f)
    (app
      (var (e "ghc-internal" "GHC.Internal.CString" "unpackCString#"))
      (lit (string #vu8(98 97 114)))))

  ;; hello = "hello\0\255"#: an Addr# top, index 2
  (nonrec
    (id
      (e "main" "Strings" "hello")
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
      addr
      #f)
    (lit (string #vu8(104 101 108 108 111 0 255))))

  ;; useHello = unpackCString# hello
  (nonrec
    (id
      (e "main" "Strings" "useHello")
      (tcon
        (e "ghc-internal" "GHC.Internal.Types" "List")
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Char")))
      lifted
      #f)
    (app
      (var (e "ghc-internal" "GHC.Internal.CString" "unpackCString#"))
      (var (e "main" "Strings" "hello"))))

  ;; fooTop = "foo"#: an Addr# top with an earlier string's bytes, index 0
  (nonrec
    (id
      (e "main" "Strings" "fooTop")
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
      addr
      #f)
    (lit (string #vu8(102 111 111))))

  ;; idS = \y -> y
  (nonrec
    (id
      (e "main" "Strings" "idS")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Char")))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Char"))))
      lifted
      #f)
    (lam
      ((id
         (l "y" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "List")
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Char")))
         lifted
         #f))
      (var (l "y" 0))))

  ;; inThunk = \x -> idS (unpackCString# "baz"#): in a thunk arg, index 3
  (nonrec
    (id
      (e "main" "Strings" "inThunk")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Char"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "main" "Strings" "idS"))
        (app
          (var (e "ghc-internal" "GHC.Internal.CString" "unpackCString#"))
          (lit (string #vu8(98 97 122)))))))

  ;; localLet = \x -> let s = "loc"# in unpackCString# s: index 4
  (nonrec
    (id
      (e "main" "Strings" "localLet")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Char"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (let
        (nonrec
          (id (l "s" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")) addr #f)
          (lit (string #vu8(108 111 99))))
        (app
          (var (e "ghc-internal" "GHC.Internal.CString" "unpackCString#"))
          (var (l "s" 1))))))

  ;; scrut = \x -> case "scr"# of s { DEFAULT -> unpackCString# s }: index 5
  (nonrec
    (id
      (e "main" "Strings" "scrut")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Char"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (case
        (lit (string #vu8(115 99 114)))
        (id (l "s" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")) addr #f)
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Char")))
        ((alt default ()
           (app
             (var (e "ghc-internal" "GHC.Internal.CString" "unpackCString#"))
             (var (l "s" 1))))))))

  ;; empty = unpackCString# ""#: index 6
  (nonrec
    (id
      (e "main" "Strings" "empty")
      (tcon
        (e "ghc-internal" "GHC.Internal.Types" "List")
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Char")))
      lifted
      #f)
    (app
      (var (e "ghc-internal" "GHC.Internal.CString" "unpackCString#"))
      (lit (string #vu8()))))

  ;; name = TrNameS "Shape"#: a static con, index 7
  (nonrec
    (id
      (e "main" "Strings" "name")
      (tcon (e "ghc-internal" "GHC.Internal.Types" "TrName"))
      lifted
      #f)
    (app
      (var (e "ghc-internal" "GHC.Internal.Types" "TrNameS"))
      (lit (string #vu8(83 104 97 112 101)))))

  ;; mod = Module (TrNameS "main"#) (TrNameS "Strings"#): a CAF, 8 and 9
  (nonrec
    (id
      (e "main" "Strings" "mod")
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Module"))
      lifted
      #f)
    (app
      (var (e "ghc-internal" "GHC.Internal.Types" "Module"))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "TrNameS"))
        (lit (string #vu8(109 97 105 110))))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "TrNameS"))
        (lit (string #vu8(83 116 114 105 110 103 115))))))

  ;; dbl = D# 0.1, flt = F# -1.5: static cons, the literals exact
  (nonrec
    (id
      (e "main" "Strings" "dbl")
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Double"))
      lifted
      #f)
    (app (var (e "ghc-internal" "GHC.Internal.Types" "D#")) (lit (num double 1/10))))
  (nonrec
    (id
      (e "main" "Strings" "flt")
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Float"))
      lifted
      #f)
    (app (var (e "ghc-internal" "GHC.Internal.Types" "F#")) (lit (num float -3/2))))

  ;; big = IP 2^64: a bignat atom, a static con
  (nonrec
    (id
      (e "main" "Strings" "big")
      (tcon (e "ghc-internal" "GHC.Internal.Bignum.Integer" "Integer"))
      lifted
      #f)
    (app
      (var (e "ghc-internal" "GHC.Internal.Bignum.Integer" "IP"))
      (lit (bignat 18446744073709551616)))))
