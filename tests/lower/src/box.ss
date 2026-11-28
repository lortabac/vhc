;;; The source of tests/lower/box.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
'((vhc-core 2)
  (header "main" "Box" (flags 1 () ()) ((dep "ghc-internal" "GHC.Internal.Base")) () #t)

  ;; data B = B Int#: a box
  (data
    (e "main" "Box" "B")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Box" "B")
       1
       ()
       ()
       ((field one
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          int
          (srcbang unpnone strnone)
          lazy
          #f))
       (tcon (e "main" "Box" "B"))
       (e "main" "Box" "B")
       ((reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
       #f)))

  ;; data BA = BA ByteArray#: an unlifted box
  (data
    (e "main" "Box" "BA")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Box" "BA")
       1
       ()
       ()
       ((field one
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))
          unlifted
          (srcbang unpnone strnone)
          lazy
          #f))
       (tcon (e "main" "Box" "BA"))
       (e "main" "Box" "BA")
       ((reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")) unlifted #f))
       #f)))

  ;; data BE = forall a. BE Int#: a box with an existential
  (data
    (e "main" "Box" "BE")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Box" "BE")
       1
       ((tybndr
          (l "a" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))))
       ()
       ((field one
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          int
          (srcbang unpnone strnone)
          lazy
          #f))
       (tcon (e "main" "Box" "BE"))
       (e "main" "Box" "BE")
       ((reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
       #f)))

  ;; data R = R Int: a record, no box
  (data
    (e "main" "Box" "R")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Box" "R")
       1
       ()
       ()
       ((field one
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          lifted
          (srcbang unpnone strnone)
          lazy
          #f))
       (tcon (e "main" "Box" "R"))
       (e "main" "Box" "R")
       ((reparg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
       #f)))

  ;; data TwoI = TA Int# | TB Int#: two cons, no box
  (data
    (e "main" "Box" "TwoI")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Box" "TA")
       1
       ()
       ()
       ((field one
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          int
          (srcbang unpnone strnone)
          lazy
          #f))
       (tcon (e "main" "Box" "TwoI"))
       (e "main" "Box" "TA")
       ((reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
       #f)
     (con
       (e "main" "Box" "TB")
       2
       ()
       ()
       ((field one
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          int
          (srcbang unpnone strnone)
          lazy
          #f))
       (tcon (e "main" "Box" "TwoI"))
       (e "main" "Box" "TB")
       ((reparg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
       #f)))

  ;; data Z a where Z :: (a ~# Int) => Z a: one zero field, a tag
  (data
    (e "main" "Box" "Z")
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
       (e "main" "Box" "Z")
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
       ()
       (tcon (e "main" "Box" "Z") (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
       (e "main" "Box" "Z")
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
          #f))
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

  ;; unI: \x -> case x of b { I# n -> n }
  (nonrec
    (id
      (e "main" "Box" "unI")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (case
        (var (l "x" 0))
        (id (l "b" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "I#"))
           ((id (l "n" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
           (var (l "n" 2)))))))

  ;; again: \x -> case x of b { I# n -> case b of c { I# m -> m } }: c is an alias
  (nonrec
    (id
      (e "main" "Box" "again")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (case
        (var (l "x" 0))
        (id (l "b" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "I#"))
           ((id (l "n" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
           (case
             (var (l "b" 1))
             (id (l "c" 3) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
             ((alt
                (acon (e "ghc-internal" "GHC.Internal.Types" "I#"))
                ((id (l "m" 4) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
                (var (l "m" 4))))))))))

  ;; dflt: \x -> case x of b { DEFAULT -> 0#; I# n -> n }: the default goes
  (nonrec
    (id
      (e "main" "Box" "dflt")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (case
        (var (l "x" 0))
        (id (l "b" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        ((alt default () (lit (num int 0)))
         (alt
           (acon (e "ghc-internal" "GHC.Internal.Types" "I#"))
           ((id (l "n" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
           (var (l "n" 2)))))))

  ;; onlyDflt: \x -> case x of b { DEFAULT -> b }: generic
  (nonrec
    (id
      (e "main" "Box" "onlyDflt")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (case
        (var (l "x" 0))
        (id (l "b" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt default () (var (l "b" 1)))))))

  ;; own: \(x :: B) -> case x of b { B n -> n }
  (nonrec
    (id
      (e "main" "Box" "own")
      (arrow tt many
        (tcon (e "main" "Box" "B"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "main" "Box" "B")) lifted #f))
      (case
        (var (l "x" 0))
        (id (l "b" 1) (tcon (e "main" "Box" "B")) lifted #f)
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        ((alt
           (acon (e "main" "Box" "B"))
           ((id (l "n" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
           (var (l "n" 2)))))))

  ;; unlBox: \(x :: BA) -> case x of b { BA a -> a }
  (nonrec
    (id
      (e "main" "Box" "unlBox")
      (arrow tt many
        (tcon (e "main" "Box" "BA"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "main" "Box" "BA")) lifted #f))
      (case
        (var (l "x" 0))
        (id (l "b" 1) (tcon (e "main" "Box" "BA")) lifted #f)
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))
        ((alt
           (acon (e "main" "Box" "BA"))
           ((id
              (l "a" 2)
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#"))
              unlifted
              #f))
           (var (l "a" 2)))))))

  ;; exBox: \(x :: BE) -> case x of b { BE @a n -> n }
  (nonrec
    (id
      (e "main" "Box" "exBox")
      (arrow tt many
        (tcon (e "main" "Box" "BE"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "main" "Box" "BE")) lifted #f))
      (case
        (var (l "x" 0))
        (id (l "b" 1) (tcon (e "main" "Box" "BE")) lifted #f)
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        ((alt
           (acon (e "main" "Box" "BE"))
           ((tybndr
              (l "a" 2)
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
            (id (l "n" 3) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
           (var (l "n" 3)))))))

  ;; rec: \(x :: R) -> case x of b { R y -> y }: generic
  (nonrec
    (id
      (e "main" "Box" "rec")
      (arrow tt many
        (tcon (e "main" "Box" "R"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "main" "Box" "R")) lifted #f))
      (case
        (var (l "x" 0))
        (id (l "b" 1) (tcon (e "main" "Box" "R")) lifted #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt
           (acon (e "main" "Box" "R"))
           ((id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
           (var (l "y" 2)))))))

  ;; twoI: \(x :: TwoI) -> case x of b { TA n -> n; TB m -> m }: generic
  (nonrec
    (id
      (e "main" "Box" "twoI")
      (arrow tt many
        (tcon (e "main" "Box" "TwoI"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "main" "Box" "TwoI")) lifted #f))
      (case
        (var (l "x" 0))
        (id (l "b" 1) (tcon (e "main" "Box" "TwoI")) lifted #f)
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        ((alt
           (acon (e "main" "Box" "TA"))
           ((id (l "n" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
           (var (l "n" 2)))
         (alt
           (acon (e "main" "Box" "TB"))
           ((id (l "m" 3) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
           (var (l "m" 3)))))))

  ;; zcase: \@a (x :: Z a) -> case x of b { Z co -> 0# }: generic
  (nonrec
    (id
      (e "main" "Box" "zcase")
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
          (tcon (e "main" "Box" "Z") (tv (l "a" 0)))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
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
       (id (l "x" 2) (tcon (e "main" "Box" "Z") (tv (l "a" 1))) lifted #f))
      (case
        (var (l "x" 2))
        (id (l "b" 3) (tcon (e "main" "Box" "Z") (tv (l "a" 1))) lifted #f)
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        ((alt
           (acon (e "main" "Box" "Z"))
           ((cobndr
              (l "co" 4)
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
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
           (lit (num int 0))))))))
