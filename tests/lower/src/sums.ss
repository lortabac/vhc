;;; The source of tests/lower/sums.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
'((vhc-core 2)
  (header "main" "Sums" (flags 1 () ()) ((dep "ghc-internal" "GHC.Internal.Base")) () #t)
  (data
    (e "main" "Sums" "Q")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Sums" "Q")
       1
       ()
       ()
       ((field one
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "[]")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (sum word lifted)
          (srcbang unpnone strnone)
          strict
          #f))
       (tcon (e "main" "Sums" "Q"))
       (e "main" "Sums" "Q")
       ((reparg
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "[]")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (sum word lifted)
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
    (e "ghc-internal" "GHC.Internal.Prim" "int64ToInt#")
    (arrow tt many
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int64#"))
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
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
    (e "ghc-internal" "GHC.Internal.Types" "(# _| | #)")
    (forall
      (tybndr (l "k0" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
      specified
      (forall
        (tybndr (l "k1" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
        specified
        (forall
          (tybndr (l "k2" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
          specified
          (forall
            (tybndr
              (l "a" 3)
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k0" 0))))
            specified
            (forall
              (tybndr
                (l "b" 4)
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k1" 1))))
              specified
              (forall
                (tybndr
                  (l "c" 5)
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k2" 2))))
                specified
                (arrow tt one
                  (tv (l "a" 3))
                  (tcon
                    (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
                    (tv (l "k0" 0))
                    (tv (l "k1" 1))
                    (tv (l "k2" 2))
                    (tv (l "a" 3))
                    (tv (l "b" 4))
                    (tv (l "c" 5))))))))))
    lifted
    worker)
  (extid
    (e "ghc-internal" "GHC.Internal.Types" "(# | |_ #)")
    (forall
      (tybndr (l "k0" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
      specified
      (forall
        (tybndr (l "k1" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
        specified
        (forall
          (tybndr (l "k2" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
          specified
          (forall
            (tybndr
              (l "a" 3)
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k0" 0))))
            specified
            (forall
              (tybndr
                (l "b" 4)
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k1" 1))))
              specified
              (forall
                (tybndr
                  (l "c" 5)
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k2" 2))))
                specified
                (arrow tt one
                  (tv (l "c" 5))
                  (tcon
                    (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
                    (tv (l "k0" 0))
                    (tv (l "k1" 1))
                    (tv (l "k2" 2))
                    (tv (l "a" 3))
                    (tv (l "b" 4))
                    (tv (l "c" 5))))))))))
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
    (e "ghc-internal" "GHC.Internal.Types" "(# |_| #)")
    (forall
      (tybndr (l "k0" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
      specified
      (forall
        (tybndr (l "k1" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
        specified
        (forall
          (tybndr (l "k2" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
          specified
          (forall
            (tybndr
              (l "a" 3)
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k0" 0))))
            specified
            (forall
              (tybndr
                (l "b" 4)
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k1" 1))))
              specified
              (forall
                (tybndr
                  (l "c" 5)
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k2" 2))))
                specified
                (arrow tt one
                  (tv (l "b" 4))
                  (tcon
                    (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
                    (tv (l "k0" 0))
                    (tv (l "k1" 1))
                    (tv (l "k2" 2))
                    (tv (l "a" 3))
                    (tv (l "b" 4))
                    (tv (l "c" 5))))))))))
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
      (e "ghc-internal" "GHC.Internal.Prim" "Int64#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Int64Rep")))))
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
      (e "ghc-internal" "GHC.Internal.Prim" "Word8#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Word8Rep")))))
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
      (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
      ((tcb
         (tybndr (l "k0" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
         (named specified))
       (tcb
         (tybndr (l "k1" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
         (named specified))
       (tcb
         (tybndr (l "k2" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
         (named specified))
       (tcb
         (tybndr
           (l "a" 3)
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k0" 0))))
         anon)
       (tcb
         (tybndr
           (l "b" 4)
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k1" 1))))
         anon)
       (tcb
         (tybndr
           (l "c" 5)
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "k2" 2))))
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
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tv (l "k2" 2))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))))))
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

  ;; mk1a = \x -> (# x | #): tag 1, x, void for the unlifted slot
  (nonrec
    (id
      (e "main" "Sums" "mk1a")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
        (var (l "x" 0)))))

  ;; mk1b = \b -> (# | b #): tag 2, void for the lifted slot, b
  (nonrec
    (id
      (e "main" "Sums" "mk1b")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))))
      lifted
      #f)
    (lam
      ((id (l "b" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")) unlifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "(# |_ #)"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
        (var (l "b" 0)))))

  ;; cs1 = \s -> case s of w { (# x | #) -> x; (# | b #) -> I# 0# }: no default
  (nonrec
    (id
      (e "main" "Sums" "cs1")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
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
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
         (sum word lifted unlifted)
         #f))
      (case
        (var (l "s" 0))
        (id
          (l "w" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
          (sum word lifted unlifted)
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
           ((id (l "x" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
           (var (l "x" 2)))
         (alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# |_ #)"))
           ((id
              (l "b" 3)
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))
              unlifted
              #f))
           (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 0))))))))

  ;; mk2 = \w -> (# | w | #): a cast of Word8# into the word slot
  (nonrec
    (id
      (e "main" "Sums" "mk2")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Word8Rep"))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))))
      lifted
      #f)
    (lam
      ((id (l "w" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#")) word8 #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "(# |_| #)"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Word8Rep")))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")))
        (var (l "w" 0)))))

  ;; lit2 = \x -> (# 7# | | #): a literal cast
  (nonrec
    (id
      (e "main" "Sums" "lit2")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Word8Rep"))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "(# _| | #)"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Word8Rep")))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")))
        (lit (num int 7)))))

  ;; cs2 = \s -> case s of w { DEFAULT -> 0#; (# i | | #) -> i }: default and one acon
  (nonrec
    (id
      (e "main" "Sums" "cs2")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Word8Rep"))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id
         (l "s" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
           (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
           (tprom (e "ghc-internal" "GHC.Internal.Types" "Word8Rep"))
           (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")))
         (sum word word)
         #f))
      (case
        (var (l "s" 0))
        (id
          (l "w" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Word8Rep"))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")))
          (sum word word)
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        ((alt default () (lit (num int 0)))
         (alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# _| | #)"))
           ((id (l "i" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
           (var (l "i" 2)))))))

  ;; lone = \s -> case s of w { (# | | a #) -> a }: a lone acon, no tag test
  (nonrec
    (id
      (e "main" "Sums" "lone")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Word8Rep"))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")))
      lifted
      #f)
    (lam
      ((id
         (l "s" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
           (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
           (tprom (e "ghc-internal" "GHC.Internal.Types" "Word8Rep"))
           (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")))
         (sum word word)
         #f))
      (case
        (var (l "s" 0))
        (id
          (l "w" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Word8Rep"))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")))
          (sum word word)
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# | |_ #)"))
           ((id (l "a" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")) addr #f))
           (var (l "a" 2)))))))

  ;; mk3 = \x y -> (# (# x, y #) | #): x widened into the word64 slot
  (nonrec
    (id
      (e "main" "Sums" "mk3")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" ":")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Int64Rep"))
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int64#")))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "y" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" ":")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))))))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Int64Rep")))
        (tyarg
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int64#")))
        (app
          (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
          (var (l "x" 0))
          (var (l "y" 1))))))

  ;; mk3b = \n -> (# | n #): a word dummy
  (nonrec
    (id
      (e "main" "Sums" "mk3b")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int64#"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" ":")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Int64Rep"))
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int64#"))))
      lifted
      #f)
    (lam
      ((id (l "n" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int64#")) int64 #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "(# |_ #)"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" ":")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))))))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Int64Rep")))
        (tyarg
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int64#")))
        (var (l "n" 0)))))

  ;; cs3 = \s -> case s of w { (# t | #) -> case t of (# a, b #) -> a +# b; (# | n #) -> … }
  (nonrec
    (id
      (e "main" "Sums" "cs3")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" ":")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Int64Rep"))
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int64#")))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id
         (l "s" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" ":")
               (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
               (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" ":")
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                 (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "[]")
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
           (tprom (e "ghc-internal" "GHC.Internal.Types" "Int64Rep"))
           (tcon
             (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
             (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int64#")))
         (sum word word64 word)
         #f))
      (case
        (var (l "s" 0))
        (id
          (l "w" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" ":")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Int64Rep"))
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int64#")))
          (sum word word64 word)
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
           ((id
              (l "t" 2)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
              (tuple int int)
              #f))
           (case
             (var (l "t" 2))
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
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
             ((alt
                (acon (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
                ((id (l "a" 4) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
                 (id (l "b" 5) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
                (app
                  (var (e "ghc-internal" "GHC.Internal.Prim" "+#"))
                  (var (l "a" 4))
                  (var (l "b" 5)))))))
         (alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# |_ #)"))
           ((id (l "n" 6) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int64#")) int64 #f))
           (app (var (e "ghc-internal" "GHC.Internal.Prim" "int64ToInt#")) (var (l "n" 6))))))))

  ;; mk4 = \f -> (# f | | #): word64 and double dummies
  (nonrec
    (id
      (e "main" "Sums" "mk4")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Float#"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "FloatRep"))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Word64Rep"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Float#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word64#"))))
      lifted
      #f)
    (lam
      ((id (l "f" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Float#")) float #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "(# _| | #)"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "FloatRep")))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep")))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Word64Rep")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Float#")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word64#")))
        (var (l "f" 0)))))

  ;; cs4 = \s -> case s of w { DEFAULT -> 0.0##; (# | d | #) -> d }
  (nonrec
    (id
      (e "main" "Sums" "cs4")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "FloatRep"))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Word64Rep"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Float#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word64#")))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")))
      lifted
      #f)
    (lam
      ((id
         (l "s" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
           (tprom (e "ghc-internal" "GHC.Internal.Types" "FloatRep"))
           (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
           (tprom (e "ghc-internal" "GHC.Internal.Types" "Word64Rep"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Float#"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word64#")))
         (sum word word64 float double)
         #f))
      (case
        (var (l "s" 0))
        (id
          (l "w" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "FloatRep"))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Word64Rep"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Float#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word64#")))
          (sum word word64 float double)
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
        ((alt default () (lit (num double 0)))
         (alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# |_| #)"))
           ((id (l "d" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")) double #f))
           (var (l "d" 2)))))))

  ;; pass = \s -> cs1 s: a sum param passed on
  (nonrec
    (id
      (e "main" "Sums" "pass")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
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
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
         (sum word lifted unlifted)
         #f))
      (app (var (e "main" "Sums" "cs1")) (var (l "s" 0)))))

  ;; arg = \x -> cs1 (# x | #): the atoms inline
  (nonrec
    (id
      (e "main" "Sums" "arg")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "main" "Sums" "cs1"))
        (app
          (var (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
          (tyarg
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tyarg
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted"))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
          (var (l "x" 0))))))

  ;; call = \g x -> case g x of w { (# y | #) -> y; (# | b #) -> I# 0# }: a let-values
  (nonrec
    (id
      (e "main" "Sums" "call")
      (arrow tt many
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))))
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
             (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))))
         lifted
         #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (case
        (app (var (l "g" 0)) (var (l "x" 1)))
        (id
          (l "w" 2)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
          (sum word lifted unlifted)
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
           ((id (l "x" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
           (var (l "x" 3)))
         (alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# |_ #)"))
           ((id
              (l "b" 4)
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))
              unlifted
              #f))
           (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 0))))))))

  ;; whole = \s -> case s of w { DEFAULT -> cs1 w; (# | b #) -> I# 0# }: w used whole
  (nonrec
    (id
      (e "main" "Sums" "whole")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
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
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
         (sum word lifted unlifted)
         #f))
      (case
        (var (l "s" 0))
        (id
          (l "w" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
          (sum word lifted unlifted)
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt default () (app (var (e "main" "Sums" "cs1")) (var (l "w" 1))))
         (alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# |_ #)"))
           ((id
              (l "b" 2)
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))
              unlifted
              #f))
           (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 0))))))))

  ;; lets = \x -> let t = (# x | #) in cs1 t: no IR binding
  (nonrec
    (id
      (e "main" "Sums" "lets")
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
            (l "t" 1)
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
            (sum word lifted unlifted)
            #f)
          (app
            (var (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
            (tyarg
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
            (tyarg
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted"))))
            (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
            (var (l "x" 0))))
        (app (var (e "main" "Sums" "cs1")) (var (l "t" 1))))))

  ;; bare = (# _| #) @…: an eta fun
  (nonrec
    (id
      (e "main" "Sums" "bare")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))))
      lifted
      #f)
    (app
      (var (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
      (tyarg
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      (tyarg
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted"))))
      (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))))

  ;; mk5 = \x -> (# (##) | #): a zero field has no slot
  (nonrec
    (id
      (e "main" "Sums" "mk5")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "[]")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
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
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (var (e "ghc-internal" "GHC.Internal.Types" "(##)")))))

  ;; cs5 = \f s -> case s of w { (# u | #) -> f u; (# | x #) -> x }: u is void
  (nonrec
    (id
      (e "main" "Sums" "cs5")
      (arrow tt many
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "[]")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id
         (l "f" 0)
         (arrow tt many
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f)
       (id
         (l "s" 1)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "[]")
               (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         (sum word lifted)
         #f))
      (case
        (var (l "s" 1))
        (id
          (l "w" 2)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "[]")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (sum word lifted)
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
           ((id (l "u" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#")) zero #f))
           (app (var (l "f" 0)) (var (l "u" 3))))
         (alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# |_ #)"))
           ((id (l "x" 4) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
           (var (l "x" 4)))))))

  ;; mkq = \x -> Q (# | x #): x not forced, the REPARG is strict
  (nonrec
    (id
      (e "main" "Sums" "mkq")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "main" "Sums" "Q")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "main" "Sums" "Q"))
        (app
          (var (e "ghc-internal" "GHC.Internal.Types" "(# |_ #)"))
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
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (var (l "x" 0))))))

  ;; getq = \q -> case q of w { Q m -> case m of w2 { (# u | #) -> I# 0#; (# | x #) -> x } }
  (nonrec
    (id
      (e "main" "Sums" "getq")
      (arrow tt many
        (tcon (e "main" "Sums" "Q"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "q" 0) (tcon (e "main" "Sums" "Q")) lifted #f))
      (case
        (var (l "q" 0))
        (id (l "w" 1) (tcon (e "main" "Sums" "Q")) lifted #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt
           (acon (e "main" "Sums" "Q"))
           ((id
              (l "m" 2)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              (sum word lifted)
              #f))
           (case
             (var (l "m" 2))
             (id
               (l "w" 3)
               (tcon
                 (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                   (tprom
                     (e "ghc-internal" "GHC.Internal.Types" "[]")
                     (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                   (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
               (sum word lifted)
               #f)
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
             ((alt
                (acon (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
                ((id
                   (l "u" 4)
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
                   zero
                   #f))
                (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 0))))
              (alt
                (acon (e "ghc-internal" "GHC.Internal.Types" "(# |_ #)"))
                ((id
                   (l "x" 5)
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                   lifted
                   #f))
                (var (l "x" 5))))))))))

  ;; unks = \f s -> f s: an unknown callee, its param rep from its TYPE
  (nonrec
    (id
      (e "main" "Sums" "unks")
      (arrow tt many
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id
         (l "f" 0)
         (arrow tt many
           (tcon
             (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f)
       (id
         (l "s" 1)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
         (sum word lifted unlifted)
         #f))
      (app (var (l "f" 0)) (var (l "s" 1)))))

  ;; nest = \x -> (# (# x | #) | #): a sum field of a sum
  (nonrec
    (id
      (e "main" "Sums" "nest")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "SumRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" ":")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "SumRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" ":")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))))))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep")))
        (tyarg
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")))
        (app
          (var (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
          (tyarg
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tyarg
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted"))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
          (var (l "x" 0))))))

  ;; nestd = \d -> (# | d #)
  (nonrec
    (id
      (e "main" "Sums" "nestd")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "SumRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" ":")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))))
      lifted
      #f)
    (lam
      ((id (l "d" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")) double #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "(# |_ #)"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "SumRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" ":")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))))))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep")))
        (tyarg
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")))
        (var (l "d" 0)))))

  ;; cn = \s -> case s of w { (# t | #) -> case t of v { (# x | #) -> x; (# | b #) -> I# 0# };
  ;;                         (# | d #) -> I# 1# }: a case on the inner sum's slots
  (nonrec
    (id
      (e "main" "Sums" "cn")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "SumRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" ":")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "s" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "SumRep")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" ":")
               (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                 (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" ":")
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                   (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "[]")
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
           (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
           (tcon
             (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")))
         (sum word lifted unlifted word double)
         #f))
      (case
        (var (l "s" 0))
        (id
          (l "w" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "SumRep")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" ":")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                    (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep"))
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")))
          (sum word lifted unlifted word double)
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
           ((id
              (l "s" 2)
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
              (sum word lifted unlifted)
              #f))
           (case
             (var (l "s" 2))
             (id
               (l "v" 3)
               (tcon
                 (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                   (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
                 (tprom
                   (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                   (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                 (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
               (sum word lifted unlifted)
               #f)
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
             ((alt
                (acon (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
                ((id
                   (l "x" 4)
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                   lifted
                   #f))
                (var (l "x" 4)))
              (alt
                (acon (e "ghc-internal" "GHC.Internal.Types" "(# |_ #)"))
                ((id
                   (l "b" 5)
                   (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))
                   unlifted
                   #f))
                (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 0)))))))
         (alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# |_ #)"))
           ((id (l "d" 6) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#")) double #f))
           (app (var (e "ghc-internal" "GHC.Internal.Types" "I#")) (lit (num int 1))))))))

  ;; known = \x -> case (# x | | #) of w { (# y | | #) -> y }: a lone acon on a worker app
  (nonrec
    (id
      (e "main" "Sums" "known")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (case
        (app
          (var (e "ghc-internal" "GHC.Internal.Types" "(# _| | #)"))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Word8Rep")))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")))
          (var (l "x" 0)))
        (id
          (l "w" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Word8Rep"))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")))
          (sum word word)
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# _| | #)"))
           ((id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
           (var (l "y" 2)))))))

  ;; tup = \x -> (# 3#, (# x | #) #): a sum in a tuple
  (nonrec
    (id
      (e "main" "Sums" "tup")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "SumRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" ":")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Types" "(#,#)"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "SumRep")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" ":")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" ":")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "[]")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
        (tyarg
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))))
        (lit (num int 3))
        (app
          (var (e "ghc-internal" "GHC.Internal.Types" "(# _| #)"))
          (tyarg
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tyarg
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted"))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
          (var (l "x" 0))))))

  ;; three = \s -> case s of w { DEFAULT -> 0#; (# i | | #) -> i; (# | | a #) -> 1# }
  (nonrec
    (id
      (e "main" "Sums" "three")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Word8Rep"))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id
         (l "s" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
           (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
           (tprom (e "ghc-internal" "GHC.Internal.Types" "Word8Rep"))
           (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")))
         (sum word word)
         #f))
      (case
        (var (l "s" 0))
        (id
          (l "w" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum3#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Word8Rep"))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word8#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")))
          (sum word word)
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        ((alt default () (lit (num int 0)))
         (alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# _| | #)"))
           ((id (l "i" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
           (var (l "i" 2)))
         (alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "(# | |_ #)"))
           ((id (l "a" 3) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")) addr #f))
           (lit (num int 1)))))))

  ;; emps = \s -> case s of w {}: EmptyCase on a sum
  (nonrec
    (id
      (e "main" "Sums" "emps")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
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
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
         (sum word lifted unlifted)
         #f))
      (case
        (var (l "s" 0))
        (id
          (l "w" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Sum2#")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
          (sum word lifted unlifted)
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ())))

  ;; empt = \t -> case t of w {}: EmptyCase on a tuple
  (nonrec
    (id
      (e "main" "Sums" "empt")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
          (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "t" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
           (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
           (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
         (tuple int int)
         #f))
      (case
        (var (l "t" 0))
        (id
          (l "w" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
          (tuple int int)
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ()))))
