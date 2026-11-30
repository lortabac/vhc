;;; The source of tests/lower/magic.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
'((vhc-core 2)
  (header "main" "Magic" (flags 1 () ()) ((dep "ghc-internal" "GHC.Internal.Base")) () #t)
  (data
    (e "main" "Magic" "T3")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Magic" "A")
       1
       ()
       ()
       ()
       (tcon (e "main" "Magic" "T3"))
       (e "main" "Magic" "A")
       ()
       #f)
     (con
       (e "main" "Magic" "B")
       2
       ()
       ()
       ()
       (tcon (e "main" "Magic" "T3"))
       (e "main" "Magic" "B")
       ()
       #f)
     (con
       (e "main" "Magic" "C")
       3
       ()
       ()
       ()
       (tcon (e "main" "Magic" "T3"))
       (e "main" "Magic" "C")
       ()
       #f)))
  (extid
    (e "ghc-internal" "GHC.Internal.Magic" "C:DataToTag")
    (forall
      (tybndr (l "lev" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity")))
      inferred
      (forall
        (tybndr
          (l "a" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "BoxedRep") (tv (l "lev" 0)))))
        specified
        (arrow tc many
          (arrow tt many
            (tv (l "a" 1))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
          (tcon
            (e "ghc-internal" "GHC.Internal.Magic" "DataToTag")
            (tv (l "lev" 0))
            (tv (l "a" 1))))))
    lifted
    worker)
  (extid
    (e "ghc-internal" "GHC.Internal.Magic" "dataToTag#")
    (forall
      (tybndr (l "lev" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity")))
      inferred
      (forall
        (tybndr
          (l "a" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "BoxedRep") (tv (l "lev" 0)))))
        specified
        (arrow ct many
          (tcon
            (e "ghc-internal" "GHC.Internal.Magic" "DataToTag")
            (tv (l "lev" 0))
            (tv (l "a" 1)))
          (arrow tt many
            (tv (l "a" 1))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))))
    lifted
    classop)
  (extid
    (e "ghc-internal" "GHC.Internal.Magic" "lazy")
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
    (e "ghc-internal" "GHC.Internal.Magic" "runRW#")
    (forall
      (tybndr (l "r" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
      specified
      (forall
        (tybndr
          (l "o" 1)
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "r" 0))))
        specified
        (arrow tt many
          (arrow tt many
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "State#")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
            (tv (l "o" 1)))
          (tv (l "o" 1)))))
    lifted
    vanilla)
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "coerce")
    (forall
      (tybndr (l "r" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
      inferred
      (forall
        (tybndr
          (l "a" 1)
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "r" 0))))
        specified
        (forall
          (tybndr
            (l "b" 2)
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "r" 0))))
          specified
          (arrow ct many
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "Coercible")
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "r" 0)))
              (tv (l "a" 1))
              (tv (l "b" 2)))
            (arrow tt many (tv (l "a" 1)) (tv (l "b" 2)))))))
    lifted
    vanilla)
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "dataToTagLarge#")
    (forall
      (tybndr (l "l" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity")))
      inferred
      (forall
        (tybndr
          (l "a" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "BoxedRep") (tv (l "l" 0)))))
        specified
        (arrow tt many (tv (l "a" 1)) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))))
    lifted
    primop)
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "dataToTagSmall#")
    (forall
      (tybndr (l "l" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity")))
      inferred
      (forall
        (tybndr
          (l "a" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "BoxedRep") (tv (l "l" 0)))))
        specified
        (arrow tt many (tv (l "a" 1)) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))))
    lifted
    primop)
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "nullAddr#")
    (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
    addr
    vanilla)
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "proxy#")
    (forall
      (tybndr
        (l "k" 0)
        (tcon
          (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
      inferred
      (forall
        (tybndr (l "a" 1) (tv (l "k" 0)))
        specified
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Proxy#") (tv (l "k" 0)) (tv (l "a" 1)))))
    zero
    vanilla)
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "realWorld#")
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "State#")
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
    zero
    vanilla)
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
    (e "ghc-internal" "GHC.Internal.Prim" "void#")
    (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
    zero
    vanilla)
  (extid
    (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "unsafeCoerce#")
    (forall
      (tybndr (l "r1" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
      specified
      (forall
        (tybndr (l "r2" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
        specified
        (forall
          (tybndr
            (l "a" 2)
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "r1" 0))))
          specified
          (forall
            (tybndr
              (l "b" 3)
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "r2" 1))))
            specified
            (arrow tt many (tv (l "a" 2)) (tv (l "b" 3)))))))
    lifted
    vanilla)
  (extid
    (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "unsafeEqualityProof")
    (forall
      (tybndr
        (l "k" 0)
        (tcon
          (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
      inferred
      (forall
        (tybndr (l "a" 1) (tv (l "k" 0)))
        specified
        (forall
          (tybndr (l "b" 2) (tv (l "k" 0)))
          specified
          (tcon
            (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeEquality")
            (tv (l "k" 0))
            (tv (l "a" 1))
            (tv (l "b" 2))))))
    lifted
    vanilla)
  (extdecl
    (class
      (e "ghc-internal" "GHC.Internal.Magic" "DataToTag")
      ((tcb
         (tybndr (l "lev" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity")))
         (named inferred))
       (tcb
         (tybndr
           (l "a" 1)
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "BoxedRep") (tv (l "lev" 0)))))
         anon))
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "CONSTRAINT")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      0
      (con
        (e "ghc-internal" "GHC.Internal.Magic" "C:DataToTag")
        1
        ()
        ()
        ((field many
           (arrow tt many
             (tv (l "a" 1))
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
           lifted
           (srcbang unpnone strnone)
           lazy
           #f))
        (tcon
          (e "ghc-internal" "GHC.Internal.Magic" "DataToTag")
          (tv (l "lev" 0))
          (tv (l "a" 1)))
        (e "ghc-internal" "GHC.Internal.Magic" "C:DataToTag")
        ((reparg
           (arrow tt many
             (tv (l "a" 1))
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
           lifted
           #f))
        #f)
      #t))
  (extdecl
    (class
      (e "ghc-internal" "GHC.Internal.Types" "Coercible")
      ((tcb
         (tybndr
           (l "k" 0)
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
         (named specified))
       (tcb (tybndr (l "a" 1) (tv (l "k" 0))) anon)
       (tcb (tybndr (l "b" 2) (tv (l "k" 0))) anon))
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "CONSTRAINT")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      1
      (con
        (e "ghc-internal" "GHC.Internal.Types" "MkCoercible")
        1
        ()
        ()
        ((field many
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "~R#")
             (tv (l "k" 0))
             (tv (l "k" 0))
             (tv (l "a" 1))
             (tv (l "b" 2)))
           zero
           (srcbang unpnone strnone)
           lazy
           #f))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Coercible")
          (tv (l "k" 0))
          (tv (l "a" 1))
          (tv (l "b" 2)))
        (e "ghc-internal" "GHC.Internal.Types" "MkCoercible")
        ((reparg
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "~R#")
             (tv (l "k" 0))
             (tv (l "k" 0))
             (tv (l "a" 1))
             (tv (l "b" 2)))
           zero
           #f))
        #f)
      #f))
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
    (data
      (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeEquality")
      ((tcb
         (tybndr
           (l "k" 0)
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
         (named inferred))
       (tcb (tybndr (l "a" 1) (tv (l "k" 0))) anon)
       (tcb (tybndr (l "b" 2) (tv (l "k" 0))) anon))
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      ((con
         (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeRefl")
         1
         ()
         ((tcon
            (e "ghc-internal" "GHC.Internal.Prim" "~#")
            (tv (l "k" 0))
            (tv (l "k" 0))
            (tv (l "b" 2))
            (tv (l "a" 1))))
         ()
         (tcon
           (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeEquality")
           (tv (l "k" 0))
           (tv (l "a" 1))
           (tv (l "a" 1)))
         (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeRefl")
         ((reparg
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "~#")
              (tv (l "k" 0))
              (tv (l "k" 0))
              (tv (l "b" 2))
              (tv (l "a" 1)))
            zero
            #f))
         (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "$WUnsafeRefl")))))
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
      (e "ghc-internal" "GHC.Internal.Prim" "Proxy#")
      ((tcb
         (tybndr
           (l "k" 0)
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
         (named specified))
       (tcb (tybndr (l "a" 1) (tv (l "k" 0))) anon))
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "[]")
            (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))))))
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

  ;; sq1 = \x y -> seq x y: in tail
  (nonrec
    (id
      (e "main" "Magic" "sq1")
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
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "seq"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (var (l "x" 0))
        (var (l "y" 1)))))

  ;; sq2 = \f x y -> f (seq x y): a lazy arg, a thunk
  (nonrec
    (id
      (e "main" "Magic" "sq2")
      (arrow tt many
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
      lifted
      #f)
    (lam
      ((id
         (l "f" 0)
         (arrow tt many
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
       (id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (l "f" 0))
        (app
          (var (e "ghc-internal" "GHC.Internal.Prim" "seq"))
          (tyarg
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (var (l "x" 1))
          (var (l "y" 2))))))

  ;; sq3 = \g c -> g (seq c): partial, an eta fun (the Numeric shape)
  (nonrec
    (id
      (e "main" "Magic" "sq3")
      (arrow tt many
        (arrow tt many
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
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
           (arrow tt many
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f)
       (id (l "c" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (l "g" 0))
        (app
          (var (e "ghc-internal" "GHC.Internal.Prim" "seq"))
          (tyarg
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (var (l "c" 1))))))

  ;; sq4 = \f x -> seq (f x) x: a non-trivial first arg
  (nonrec
    (id
      (e "main" "Magic" "sq4")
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
         (l "f" 0)
         (arrow tt many
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "seq"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (app (var (l "f" 0)) (var (l "x" 1)))
        (var (l "x" 1)))))

  ;; sq5 = \x g y -> seq @(Int -> Int) x g y: over-applied
  (nonrec
    (id
      (e "main" "Magic" "sq5")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (arrow tt many
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
       (id
         (l "g" 1)
         (arrow tt many
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f)
       (id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "seq"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tyarg
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
        (var (l "x" 0))
        (var (l "g" 1))
        (var (l "y" 2)))))

  ;; sq6 = \g -> g seq: bare
  (nonrec
    (id
      (e "main" "Magic" "sq6")
      (arrow tt many
        (arrow tt many
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "g" 0)
         (arrow tt many
           (arrow tt many
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
             (arrow tt many
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app
        (var (l "g" 0))
        (app
          (var (e "ghc-internal" "GHC.Internal.Prim" "seq"))
          (tyarg
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))))

  ;; sqi = \x y -> seq @IntRep @Int @Int# x y: an unlifted second arg
  (nonrec
    (id
      (e "main" "Magic" "sqi")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
       (id (l "y" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "seq"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "IntRep")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
        (var (l "x" 0))
        (var (l "y" 1)))))

  ;; co1 = \d x -> coerce d x: x
  (nonrec
    (id
      (e "main" "Magic" "co1")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Coercible")
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id
         (l "d" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Coercible")
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "coerce"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (var (l "d" 0))
        (var (l "x" 1)))))

  ;; co2 = \d f x -> coerce d (f x)
  (nonrec
    (id
      (e "main" "Magic" "co2")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Coercible")
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (arrow tt many
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
      lifted
      #f)
    (lam
      ((id
         (l "d" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Coercible")
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f)
       (id
         (l "f" 1)
         (arrow tt many
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f)
       (id (l "x" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "coerce"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (var (l "d" 0))
        (app (var (l "f" 1)) (var (l "x" 2))))))

  ;; co3 = \d g -> g (coerce d): partial, the identity
  (nonrec
    (id
      (e "main" "Magic" "co3")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "Coercible")
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (arrow tt many
          (arrow tt many
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id
         (l "d" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "Coercible")
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f)
       (id
         (l "g" 1)
         (arrow tt many
           (arrow tt many
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app
        (var (l "g" 1))
        (app
          (var (e "ghc-internal" "GHC.Internal.Prim" "coerce"))
          (tyarg
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (var (l "d" 0))))))

  ;; uc1 = \x -> unsafeCoerce# @LiftedRep @LiftedRep @Int @Bool x
  (nonrec
    (id
      (e "main" "Magic" "uc1")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "unsafeCoerce#"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
        (var (l "x" 0)))))

  ;; rw = \g -> g realWorld# void# (proxy# @Type @Int) nullAddr#
  (nonrec
    (id
      (e "main" "Magic" "rw")
      (arrow tt many
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "State#")
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
            (arrow tt many
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "Proxy#")
                (tcon
                  (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                    (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "g" 0)
         (arrow tt many
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "State#")
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
           (arrow tt many
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Unit#"))
             (arrow tt many
               (tcon
                 (e "ghc-internal" "GHC.Internal.Prim" "Proxy#")
                 (tcon
                   (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
                   (tprom
                     (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                     (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
               (arrow tt many
                 (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#"))
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))))
         lifted
         #f))
      (app
        (var (l "g" 0))
        (var (e "ghc-internal" "GHC.Internal.Prim" "realWorld#"))
        (var (e "ghc-internal" "GHC.Internal.Prim" "void#"))
        (app
          (var (e "ghc-internal" "GHC.Internal.Prim" "proxy#"))
          (tyarg
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
        (var (e "ghc-internal" "GHC.Internal.Prim" "nullAddr#")))))
  (nonrec
    (id
      (e "main" "Magic" "dti")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Magic" "dataToTag#"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (app
          (var (e "ghc-internal" "GHC.Internal.Magic" "C:DataToTag"))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (app
            (var (e "ghc-internal" "GHC.Internal.Prim" "dataToTagSmall#"))
            (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
        (var (l "x" 0)))))
  (nonrec
    (id
      (e "main" "Magic" "dtd")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Double"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Double")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Magic" "dataToTag#"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Double")))
        (app
          (var (e "ghc-internal" "GHC.Internal.Magic" "C:DataToTag"))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Double")))
          (app
            (var (e "ghc-internal" "GHC.Internal.Prim" "dataToTagSmall#"))
            (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Double")))))
        (var (l "x" 0)))))
  (nonrec
    (id
      (e "main" "Magic" "dtb")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Magic" "dataToTag#"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
        (app
          (var (e "ghc-internal" "GHC.Internal.Magic" "C:DataToTag"))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
          (app
            (var (e "ghc-internal" "GHC.Internal.Prim" "dataToTagSmall#"))
            (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))))
        (var (l "x" 0)))))
  (nonrec
    (id
      (e "main" "Magic" "dt3")
      (arrow tt many
        (tcon (e "main" "Magic" "T3"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "main" "Magic" "T3")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Magic" "dataToTag#"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
        (tyarg (tcon (e "main" "Magic" "T3")))
        (app
          (var (e "ghc-internal" "GHC.Internal.Magic" "C:DataToTag"))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tyarg (tcon (e "main" "Magic" "T3")))
          (app
            (var (e "ghc-internal" "GHC.Internal.Prim" "dataToTagSmall#"))
            (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tyarg (tcon (e "main" "Magic" "T3")))))
        (var (l "x" 0)))))
  (nonrec
    (id
      (e "main" "Magic" "dtbl")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Magic" "dataToTag#"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
        (app
          (var (e "ghc-internal" "GHC.Internal.Magic" "C:DataToTag"))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
          (app
            (var (e "ghc-internal" "GHC.Internal.Prim" "dataToTagLarge#"))
            (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))))
        (var (l "x" 0)))))

  ;; dtv = \g -> g (C:DataToTag … (dataToTagSmall# @Lifted @Int)): the dict as a value
  (nonrec
    (id
      (e "main" "Magic" "dtv")
      (arrow tt many
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Magic" "DataToTag")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "g" 0)
         (arrow tt many
           (tcon
             (e "ghc-internal" "GHC.Internal.Magic" "DataToTag")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app
        (var (l "g" 0))
        (app
          (var (e "ghc-internal" "GHC.Internal.Magic" "C:DataToTag"))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (app
            (var (e "ghc-internal" "GHC.Internal.Prim" "dataToTagSmall#"))
            (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
            (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))))))

  ;; ue1 = \x -> case unsafeEqualityProof of wild { UnsafeRefl co -> x }
  (nonrec
    (id
      (e "main" "Magic" "ue1")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (case
        (app
          (var (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "unsafeEqualityProof"))
          (tyarg
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
        (id
          (l "wild" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeEquality")
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          lifted
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeRefl"))
           ((cobndr
              (l "co" 2)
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
           (var (l "x" 0)))))))

  ;; ue2 = \g -> case unsafeEqualityProof of wild { UnsafeRefl co -> g wild }
  (nonrec
    (id
      (e "main" "Magic" "ue2")
      (arrow tt many
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeEquality")
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "g" 0)
         (arrow tt many
           (tcon
             (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeEquality")
             (tcon
               (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                 (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (case
        (app
          (var (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "unsafeEqualityProof"))
          (tyarg
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
        (id
          (l "wild" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeEquality")
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          lifted
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeRefl"))
           ((cobndr
              (l "co" 2)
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
           (app (var (l "g" 0)) (var (l "wild" 1))))))))

  ;; lz = \x -> lazy x: an apply
  (nonrec
    (id
      (e "main" "Magic" "lz")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Magic" "lazy"))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (var (l "x" 0)))))

  ;; rr = \f -> runRW# f: an apply
  (nonrec
    (id
      (e "main" "Magic" "rr")
      (arrow tt many
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "State#")
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "f" 0)
         (arrow tt many
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "State#")
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Magic" "runRW#"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (var (l "f" 0)))))
  (nonrec
    (id
      (e "main" "Magic" "dtc")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Magic" "dataToTag#"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
        (app
          (var (e "ghc-internal" "GHC.Internal.Magic" "C:DataToTag"))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
          (cast
            (app
              (var (e "ghc-internal" "GHC.Internal.Prim" "dataToTagSmall#"))
              (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
              (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))))
            (co representational
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))))
        (var (l "x" 0)))))
  (nonrec
    (id
      (e "main" "Magic" "ue3")
      (arrow tt many
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeEquality")
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "g" 0)
         (arrow tt many
           (tcon
             (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeEquality")
             (tcon
               (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
               (tprom
                 (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                 (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (case
        (app
          (var (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "unsafeEqualityProof"))
          (tyarg
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
        (id
          (l "w1" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeEquality")
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          lifted
          #f)
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        ((alt
           (acon (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeRefl"))
           ((cobndr
              (l "c1" 2)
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
           (case
             (app
               (var (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "unsafeEqualityProof"))
               (tyarg
                 (tcon
                   (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
                   (tprom
                     (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                     (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
               (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
               (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
             (id
               (l "w2" 3)
               (tcon
                 (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeEquality")
                 (tcon
                   (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
                   (tprom
                     (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                     (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
               lifted
               #f)
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
             ((alt
                (acon (e "ghc-internal" "GHC.Internal.Unsafe.Coerce" "UnsafeRefl"))
                ((cobndr
                   (l "c2" 4)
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
                (app (var (l "g" 0)) (var (l "w2" 3))))))))))))
