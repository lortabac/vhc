;;; The source of tests/lower/prims.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
'((vhc-core 2)
  (header "main" "Prims" (flags 1 () ()) ((dep "ghc-internal" "GHC.Internal.Base")) () #t)
  (data
    (e "main" "Prims" "K")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Prims" "K")
       1
       ()
       ()
       ((field many
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
          lifted
          (srcbang unpnone strnone)
          lazy
          #f))
       (tcon (e "main" "Prims" "K"))
       (e "main" "Prims" "K")
       ((reparg
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
          lifted
          #f))
       #f)))
  (data
    (e "main" "Prims" "T3")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Prims" "A")
       1
       ()
       ()
       ()
       (tcon (e "main" "Prims" "T3"))
       (e "main" "Prims" "A")
       ()
       #f)
     (con
       (e "main" "Prims" "B")
       2
       ()
       ()
       ()
       (tcon (e "main" "Prims" "T3"))
       (e "main" "Prims" "B")
       ()
       #f)
     (con
       (e "main" "Prims" "C")
       3
       ()
       ()
       ()
       (tcon (e "main" "Prims" "T3"))
       (e "main" "Prims" "C")
       ()
       #f)))
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "*#")
    (arrow tt many
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
    lifted
    primop)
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
    (e "ghc-internal" "GHC.Internal.Prim" "-#")
    (arrow tt many
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
    lifted
    primop)
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "==#")
    (arrow tt many
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
    lifted
    primop)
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
    (e "ghc-internal" "GHC.Internal.Prim" "maskAsyncExceptions#")
    (forall
      (tybndr (l "q" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
      inferred
      (forall
        (tybndr
          (l "a" 1)
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "q" 0))))
        specified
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
              (tv (l "q" 0))
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "State#")
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
              (tv (l "a" 1))))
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
              (tv (l "q" 0))
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "State#")
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
              (tv (l "a" 1)))))))
    lifted
    primop)
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "negateInt#")
    (arrow tt many
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
    lifted
    primop)
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "newMutVar#")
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
        (forall
          (tybndr
            (l "d" 2)
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
              (tprom
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
          specified
          (arrow tt many
            (tv (l "a" 1))
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "State#") (tv (l "d" 2)))
              (tcon
                (e "ghc-internal" "GHC.Internal.Types" "Tuple2#")
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                  (tprom
                    (e "ghc-internal" "GHC.Internal.Types" "[]")
                    (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))))
                (tprom
                  (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                  (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "State#") (tv (l "d" 2)))
                (tcon
                  (e "ghc-internal" "GHC.Internal.Prim" "MutVar#")
                  (tv (l "l" 0))
                  (tv (l "d" 2))
                  (tv (l "a" 1)))))))))
    lifted
    primop)
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "quotInt#")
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
    (e "ghc-internal" "GHC.Internal.Prim" "raise#")
    (forall
      (tybndr (l "l" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity")))
      inferred
      (forall
        (tybndr (l "r" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
        inferred
        (forall
          (tybndr
            (l "a" 2)
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "BoxedRep") (tv (l "l" 0)))))
          specified
          (forall
            (tybndr
              (l "b" 3)
              (tcon (e "ghc-internal" "GHC.Internal.Prim" "TYPE") (tv (l "r" 1))))
            specified
            (arrow tt many (tv (l "a" 2)) (tv (l "b" 3)))))))
    lifted
    primop)
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "tagToEnum#")
    (forall
      (tybndr
        (l "a" 0)
        (tcon
          (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
      specified
      (arrow tt many (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) (tv (l "a" 0))))
    lifted
    primop)
  (extid
    (e "ghc-internal" "GHC.Internal.Prim" "writeMutVar#")
    (forall
      (tybndr (l "l" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity")))
      inferred
      (forall
        (tybndr
          (l "d" 1)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (forall
          (tybndr
            (l "a" 2)
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "BoxedRep") (tv (l "l" 0)))))
          specified
          (arrow tt many
            (tcon
              (e "ghc-internal" "GHC.Internal.Prim" "MutVar#")
              (tv (l "l" 0))
              (tv (l "d" 1))
              (tv (l "a" 2)))
            (arrow tt many
              (tv (l "a" 2))
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "State#") (tv (l "d" 1)))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "State#") (tv (l "d" 1)))))))))
    lifted
    primop)
  (extid
    (e "ghc-internal" "GHC.Internal.Types" "I#")
    (arrow tt one
      (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
      (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
    lifted
    worker)
  (extdecl
    (data
      (e "ghc-internal" "GHC.Internal.Maybe" "Maybe")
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
         (e "ghc-internal" "GHC.Internal.Maybe" "Nothing")
         1
         ()
         ()
         ()
         (tcon (e "ghc-internal" "GHC.Internal.Maybe" "Maybe") (tv (l "a" 0)))
         (e "ghc-internal" "GHC.Internal.Maybe" "Nothing")
         ()
         #f)
       (con
         (e "ghc-internal" "GHC.Internal.Maybe" "Just")
         2
         ()
         ()
         ((field one (tv (l "a" 0)) lifted (srcbang unpnone strnone) lazy #f))
         (tcon (e "ghc-internal" "GHC.Internal.Maybe" "Maybe") (tv (l "a" 0)))
         (e "ghc-internal" "GHC.Internal.Maybe" "Just")
         ((reparg (tv (l "a" 0)) lifted #f))
         #f))))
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
      (e "ghc-internal" "GHC.Internal.Prim" "MutVar#")
      ((tcb
         (tybndr (l "l" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity")))
         (named inferred))
       (tcb
         (tybndr
           (l "a" 1)
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
             (tprom
               (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
               (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
         anon)
       (tcb
         (tybndr
           (l "b" 2)
           (tcon
             (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "BoxedRep") (tv (l "l" 0)))))
         anon))
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted"))))))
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

  ;; plus = \x y -> x +# y: prim in tail
  (nonrec
    (id
      (e "main" "Prims" "plus")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "y" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "+#"))
        (var (l "x" 0))
        (var (l "y" 1)))))

  ;; two = \x y z -> (x +# y) *# (y -# z): two unlifted args, in order
  (nonrec
    (id
      (e "main" "Prims" "two")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "y" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "z" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "*#"))
        (app
          (var (e "ghc-internal" "GHC.Internal.Prim" "+#"))
          (var (l "x" 0))
          (var (l "y" 1)))
        (app
          (var (e "ghc-internal" "GHC.Internal.Prim" "-#"))
          (var (l "y" 1))
          (var (l "z" 2))))))

  ;; unk = \f x y -> f (x +# y): eval then apply
  (nonrec
    (id
      (e "main" "Prims" "unk")
      (arrow tt many
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
      lifted
      #f)
    (lam
      ((id
         (l "f" 0)
         (arrow tt many
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "y" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (app
        (var (l "f" 0))
        (app
          (var (e "ghc-internal" "GHC.Internal.Prim" "+#"))
          (var (l "x" 1))
          (var (l "y" 2))))))

  ;; scrut = \x y -> case x ==# y of w { DEFAULT -> y; 1# -> x }
  (nonrec
    (id
      (e "main" "Prims" "scrut")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "y" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (case
        (app
          (var (e "ghc-internal" "GHC.Internal.Prim" "==#"))
          (var (l "x" 0))
          (var (l "y" 1)))
        (id (l "w" 2) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        ((alt default () (var (l "y" 1))) (alt (alit (num int 1)) () (var (l "x" 0)))))))

  ;; bare = \g -> g negateInt#: an eta fun
  (nonrec
    (id
      (e "main" "Prims" "bare")
      (arrow tt many
        (arrow tt many
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "g" 0)
         (arrow tt many
           (arrow tt many
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app (var (l "g" 0)) (var (e "ghc-internal" "GHC.Internal.Prim" "negateInt#")))))

  ;; mask = \act -> maskAsyncExceptions# @LiftedRep @Int act: a zero-width eta param
  (nonrec
    (id
      (e "main" "Prims" "mask")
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
      ((id
         (l "act" 0)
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
         #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "maskAsyncExceptions#"))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (var (l "act" 0)))))

  ;; over = \e x -> raise# @Lifted @LiftedRep @Int @(Int -> Int) e x
  (nonrec
    (id
      (e "main" "Prims" "over")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "e" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "raise#"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
        (tyarg
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tyarg
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
        (var (l "e" 0))
        (var (l "x" 1)))))

  ;; newmv = \f x s -> newMutVar# @Lifted @Int @RealWorld (f x) s: a lazy slot, a token, a tuple in tail
  (nonrec
    (id
      (e "main" "Prims" "newmv")
      (arrow tt many
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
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
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted")))
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "State#")
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
              (tcon
                (e "ghc-internal" "GHC.Internal.Prim" "MutVar#")
                (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))
                (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))))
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
       (id
         (l "s" 2)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "State#")
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
         zero
         #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "newMutVar#"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
        (app (var (l "f" 0)) (var (l "x" 1)))
        (var (l "s" 2)))))

  ;; wmv = \mv x s -> case writeMutVar# @Lifted @RealWorld @Int mv x s of s2 { DEFAULT -> s2 }
  (nonrec
    (id
      (e "main" "Prims" "wmv")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Prim" "MutVar#")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (arrow tt many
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
         (l "mv" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "MutVar#")
           (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         unlifted
         #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
       (id
         (l "s" 2)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "State#")
           (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
         zero
         #f))
      (case
        (app
          (var (e "ghc-internal" "GHC.Internal.Prim" "writeMutVar#"))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (var (l "mv" 0))
          (var (l "x" 1))
          (var (l "s" 2)))
        (id
          (l "s2" 3)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "State#")
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
          zero
          #f)
        (tcon
          (e "ghc-internal" "GHC.Internal.Prim" "State#")
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "RealWorld")))
        ((alt default () (var (l "s2" 3)))))))

  ;; fl1 = \y -> let x = I# (y +# 1#) in x: a value, the eval outside
  (nonrec
    (id
      (e "main" "Prims" "fl1")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "y" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (let
        (nonrec
          (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
          (app
            (var (e "ghc-internal" "GHC.Internal.Types" "I#"))
            (app
              (var (e "ghc-internal" "GHC.Internal.Prim" "+#"))
              (var (l "y" 0))
              (lit (num int 1)))))
        (var (l "x" 1)))))

  ;; fl2 = \y z -> let x = I# (quotInt# y z) in x: a thunk
  (nonrec
    (id
      (e "main" "Prims" "fl2")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id (l "y" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "z" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (let
        (nonrec
          (id (l "x" 2) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
          (app
            (var (e "ghc-internal" "GHC.Internal.Types" "I#"))
            (app
              (var (e "ghc-internal" "GHC.Internal.Prim" "quotInt#"))
              (var (l "y" 0))
              (var (l "z" 1)))))
        (var (l "x" 2)))))

  ;; fl3 = \y -> let x = I# (quotInt# y 0#) in x: a thunk
  (nonrec
    (id
      (e "main" "Prims" "fl3")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "y" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (let
        (nonrec
          (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
          (app
            (var (e "ghc-internal" "GHC.Internal.Types" "I#"))
            (app
              (var (e "ghc-internal" "GHC.Internal.Prim" "quotInt#"))
              (var (l "y" 0))
              (lit (num int 0)))))
        (var (l "x" 1)))))

  ;; fl4 = \y -> let x = I# (quotInt# y 3#) in x: a value (div rule)
  (nonrec
    (id
      (e "main" "Prims" "fl4")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "y" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (let
        (nonrec
          (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
          (app
            (var (e "ghc-internal" "GHC.Internal.Types" "I#"))
            (app
              (var (e "ghc-internal" "GHC.Internal.Prim" "quotInt#"))
              (var (l "y" 0))
              (lit (num int 3)))))
        (var (l "x" 1)))))

  ;; kneg = K negateInt#: a thunk, caf in the iface
  (nonrec
    (id (e "main" "Prims" "kneg") (tcon (e "main" "Prims" "K")) lifted #f)
    (app
      (var (e "main" "Prims" "K"))
      (var (e "ghc-internal" "GHC.Internal.Prim" "negateInt#"))))

  ;; fneg = negateInt#: a CAF
  (nonrec
    (id
      (e "main" "Prims" "fneg")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (var (e "ghc-internal" "GHC.Internal.Prim" "negateInt#")))

  ;; tte = \x y -> tagToEnum# @Bool (x ==# y)
  (nonrec
    (id
      (e "main" "Prims" "tte")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f)
       (id (l "y" 1) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "tagToEnum#"))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
        (app
          (var (e "ghc-internal" "GHC.Internal.Prim" "==#"))
          (var (l "x" 0))
          (var (l "y" 1))))))

  ;; ttp = \g -> g (tagToEnum# @Bool): partial
  (nonrec
    (id
      (e "main" "Prims" "ttp")
      (arrow tt many
        (arrow tt many
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "g" 0)
         (arrow tt many
           (arrow tt many
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
             (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app
        (var (l "g" 0))
        (app
          (var (e "ghc-internal" "GHC.Internal.Prim" "tagToEnum#"))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))))))

  ;; dti = \x -> dataToTagSmall# @Lifted @Int x: a box, eval then 0
  (nonrec
    (id
      (e "main" "Prims" "dti")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "dataToTagSmall#"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (var (l "x" 0)))))

  ;; dtd = \x -> dataToTagSmall# @Lifted @Double x: a box too
  (nonrec
    (id
      (e "main" "Prims" "dtd")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Double"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Double")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "dataToTagSmall#"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Double")))
        (var (l "x" 0)))))

  ;; dtb = \x -> dataToTagSmall# @Lifted @Bool x: the prim
  (nonrec
    (id
      (e "main" "Prims" "dtb")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "dataToTagSmall#"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
        (var (l "x" 0)))))

  ;; dt3 = \x -> dataToTagSmall# @Lifted @T3 x: the prim
  (nonrec
    (id
      (e "main" "Prims" "dt3")
      (arrow tt many
        (tcon (e "main" "Prims" "T3"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "main" "Prims" "T3")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "dataToTagSmall#"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
        (tyarg (tcon (e "main" "Prims" "T3")))
        (var (l "x" 0)))))

  ;; dtl = \x -> dataToTagLarge# @Lifted @Bool x: the prim, Large
  (nonrec
    (id
      (e "main" "Prims" "dtl")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "dataToTagLarge#"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool")))
        (var (l "x" 0)))))

  ;; dtp = \g -> g (dataToTagSmall# @Lifted @Int): an eta fun with the box rule
  (nonrec
    (id
      (e "main" "Prims" "dtp")
      (arrow tt many
        (arrow tt many
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
            (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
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
             (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app
        (var (l "g" 0))
        (app
          (var (e "ghc-internal" "GHC.Internal.Prim" "dataToTagSmall#"))
          (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))))

  ;; dte = \x -> case x of w { DEFAULT -> dataToTagSmall# @Lifted @Int w }: w evaluated, no eval
  (nonrec
    (id
      (e "main" "Prims" "dte")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (case
        (var (l "x" 0))
        (id (l "w" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f)
        (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
        ((alt default ()
           (app
             (var (e "ghc-internal" "GHC.Internal.Prim" "dataToTagSmall#"))
             (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
             (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
             (var (l "w" 1))))))))
  ;; dtv = \@a (x :: a) -> dataToTagSmall# @Lifted @a x: the wrapper shape of
  ;; GHC.Internal.PrimopWrappers. At a type var: the prim.
  (nonrec
    (id
      (e "main" "Prims" "dtv")
      (forall
        (tybndr
          (l "a" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow tt many (tv (l "a" 0)) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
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
       (id (l "x" 2) (tv (l "a" 1)) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "dataToTagSmall#"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
        (tyarg (tv (l "a" 1)))
        (var (l "x" 2)))))
  ;; dtw = \@a (x :: a) -> dataToTagLarge# @Lifted @a x: the wrapper shape of
  ;; GHC.Internal.PrimopWrappers. At a type var: the prim.
  (nonrec
    (id
      (e "main" "Prims" "dtw")
      (forall
        (tybndr
          (l "a" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow tt many (tv (l "a" 0)) (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))))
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
       (id (l "x" 2) (tv (l "a" 1)) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Prim" "dataToTagLarge#"))
        (tyarg (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))
        (tyarg (tv (l "a" 1)))
        (var (l "x" 2))))))
