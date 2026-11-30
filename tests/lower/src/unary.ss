;;; The source of tests/lower/unary.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
'((vhc-core 2)
  (header "main" "Unary" (flags 1 () ()) ((dep "ghc-internal" "GHC.Internal.Base")) () #t)

  ;; class UC a where op :: a -> a (unary)
  (class
    (e "main" "Unary" "UC")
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
      (e "ghc-internal" "GHC.Internal.Prim" "CONSTRAINT")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    0
    (con
      (e "main" "Unary" "C:UC")
      1
      ()
      ()
      ((field many
         (arrow tt many (tv (l "a" 0)) (tv (l "a" 0)))
         lifted
         (srcbang unpnone strnone)
         lazy
         #f))
      (tcon (e "main" "Unary" "UC") (tv (l "a" 0)))
      (e "main" "Unary" "C:UC")
      ((reparg (arrow tt many (tv (l "a" 0)) (tv (l "a" 0))) lifted #f))
      #f)
    #t)

  ;; class UC a => V a (unary: a superclass only)
  (class
    (e "main" "Unary" "V")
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
      (e "ghc-internal" "GHC.Internal.Prim" "CONSTRAINT")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    1
    (con
      (e "main" "Unary" "C:V")
      1
      ()
      ()
      ((field many
         (tcon (e "main" "Unary" "UC") (tv (l "a" 0)))
         lifted
         (srcbang unpnone strnone)
         lazy
         #f))
      (tcon (e "main" "Unary" "V") (tv (l "a" 0)))
      (e "main" "Unary" "C:V")
      ((reparg (tcon (e "main" "Unary" "UC") (tv (l "a" 0))) lifted #f))
      #f)
    #t)

  ;; class K a where kv :: a (unary)
  (class
    (e "main" "Unary" "K")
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
      (e "ghc-internal" "GHC.Internal.Prim" "CONSTRAINT")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    0
    (con
      (e "main" "Unary" "C:K")
      1
      ()
      ()
      ((field many (tv (l "a" 0)) lifted (srcbang unpnone strnone) lazy #f))
      (tcon (e "main" "Unary" "K") (tv (l "a" 0)))
      (e "main" "Unary" "C:K")
      ((reparg (tv (l "a" 0)) lifted #f))
      #f)
    #t)

  ;; class Two a where t1, t2 :: a (not unary)
  (class
    (e "main" "Unary" "Two")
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
      (e "ghc-internal" "GHC.Internal.Prim" "CONSTRAINT")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    0
    (con
      (e "main" "Unary" "C:Two")
      1
      ()
      ()
      ((field many (tv (l "a" 0)) lifted (srcbang unpnone strnone) lazy #f)
       (field many (tv (l "a" 0)) lifted (srcbang unpnone strnone) lazy #f))
      (tcon (e "main" "Unary" "Two") (tv (l "a" 0)))
      (e "main" "Unary" "C:Two")
      ((reparg (tv (l "a" 0)) lifted #f) (reparg (tv (l "a" 0)) lifted #f))
      #f)
    #f)

  ;; data T = A | Q !T
  (data
    (e "main" "Unary" "T")
    ()
    (tcon
      (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
      (tprom
        (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
    ((con
       (e "main" "Unary" "A")
       1
       ()
       ()
       ()
       (tcon (e "main" "Unary" "T"))
       (e "main" "Unary" "A")
       ()
       #f)
     (con
       (e "main" "Unary" "Q")
       2
       ()
       ()
       ((field one
          (tcon (e "main" "Unary" "T"))
          lifted
          (srcbang unpnone strstrict)
          strict
          #f))
       (tcon (e "main" "Unary" "T"))
       (e "main" "Unary" "Q")
       ((reparg (tcon (e "main" "Unary" "T")) lifted #t))
       #f)))
  (extid
    (e "ghc-internal" "GHC.Internal.Base" "en1")
    (forall
      (tybndr
        (l "a" 0)
        (tcon
          (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
      specified
      (arrow ct many
        (tcon (e "ghc-internal" "GHC.Internal.Base" "EN") (tv (l "a" 0)))
        (tv (l "a" 0))))
    lifted
    classop)
  (extid
    (e "ghc-internal" "GHC.Internal.Base" "eop")
    (forall
      (tybndr
        (l "a" 0)
        (tcon
          (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
          (tprom
            (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
            (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
      specified
      (arrow ct many
        (tcon (e "ghc-internal" "GHC.Internal.Base" "EU") (tv (l "a" 0)))
        (arrow tt many (tv (l "a" 0)) (tv (l "a" 0)))))
    lifted
    classop)

  ;; an imported class that is not unary: EN a where en1, en2 :: a
  (extdecl
    (class
      (e "ghc-internal" "GHC.Internal.Base" "EN")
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
        (e "ghc-internal" "GHC.Internal.Prim" "CONSTRAINT")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      0
      (con
        (e "ghc-internal" "GHC.Internal.Base" "C:EN")
        1
        ()
        ()
        ((field many (tv (l "a" 0)) lifted (srcbang unpnone strnone) lazy #f)
         (field many (tv (l "a" 0)) lifted (srcbang unpnone strnone) lazy #f))
        (tcon (e "ghc-internal" "GHC.Internal.Base" "EN") (tv (l "a" 0)))
        (e "ghc-internal" "GHC.Internal.Base" "C:EN")
        ((reparg (tv (l "a" 0)) lifted #f) (reparg (tv (l "a" 0)) lifted #f))
        #f)
      #f))

  ;; an imported unary class EU a where eop :: a -> a
  (extdecl
    (class
      (e "ghc-internal" "GHC.Internal.Base" "EU")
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
        (e "ghc-internal" "GHC.Internal.Prim" "CONSTRAINT")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
      0
      (con
        (e "ghc-internal" "GHC.Internal.Base" "C:EU")
        1
        ()
        ()
        ((field many
           (arrow tt many (tv (l "a" 0)) (tv (l "a" 0)))
           lifted
           (srcbang unpnone strnone)
           lazy
           #f))
        (tcon (e "ghc-internal" "GHC.Internal.Base" "EU") (tv (l "a" 0)))
        (e "ghc-internal" "GHC.Internal.Base" "C:EU")
        ((reparg (arrow tt many (tv (l "a" 0)) (tv (l "a" 0))) lifted #f))
        #f)
      #t))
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
  (dictsel (e "main" "Unary" "op") (e "main" "Unary" "UC") 0)
  (dictsel (e "main" "Unary" "$p1V") (e "main" "Unary" "V") 0)
  (dictsel (e "main" "Unary" "kv") (e "main" "Unary" "K") 0)
  (dictsel (e "main" "Unary" "t1") (e "main" "Unary" "Two") 0)

  ;; op = \@a d -> op @a d: the own selector, fun (d) d
  (nonrec
    (id
      (e "main" "Unary" "op")
      (forall
        (tybndr
          (l "a" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow ct many
          (tcon (e "main" "Unary" "UC") (tv (l "a" 0)))
          (arrow tt many (tv (l "a" 0)) (tv (l "a" 0)))))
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
       (id (l "d" 2) (tcon (e "main" "Unary" "UC") (tv (l "a" 1))) lifted #f))
      (app (var (e "main" "Unary" "op")) (tyarg (tv (l "a" 1))) (var (l "d" 2)))))

  ;; $p1V: a superclass selector of a unary class, the same
  (nonrec
    (id
      (e "main" "Unary" "$p1V")
      (forall
        (tybndr
          (l "a" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow cc many
          (tcon (e "main" "Unary" "V") (tv (l "a" 0)))
          (tcon (e "main" "Unary" "UC") (tv (l "a" 0)))))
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
       (id (l "d" 2) (tcon (e "main" "Unary" "V") (tv (l "a" 1))) lifted #f))
      (app (var (e "main" "Unary" "$p1V")) (tyarg (tv (l "a" 1))) (var (l "d" 2)))))

  ;; kv: a unary selector whose field is a
  (nonrec
    (id
      (e "main" "Unary" "kv")
      (forall
        (tybndr
          (l "a" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow ct many (tcon (e "main" "Unary" "K") (tv (l "a" 0))) (tv (l "a" 0))))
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
       (id (l "d" 2) (tcon (e "main" "Unary" "K") (tv (l "a" 1))) lifted #f))
      (app (var (e "main" "Unary" "kv")) (tyarg (tv (l "a" 1))) (var (l "d" 2)))))

  ;; t1 = \@a d -> case d of w { C:Two x y -> x }: not unary, generic
  (nonrec
    (id
      (e "main" "Unary" "t1")
      (forall
        (tybndr
          (l "a" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow ct many (tcon (e "main" "Unary" "Two") (tv (l "a" 0))) (tv (l "a" 0))))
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
       (id (l "d" 2) (tcon (e "main" "Unary" "Two") (tv (l "a" 1))) lifted #f))
      (case
        (var (l "d" 2))
        (id (l "w" 3) (tcon (e "main" "Unary" "Two") (tv (l "a" 1))) lifted #f)
        (tv (l "a" 1))
        ((alt
           (acon (e "main" "Unary" "C:Two"))
           ((id (l "x" 4) (tv (l "a" 1)) lifted #f) (id (l "y" 5) (tv (l "a" 1)) lifted #f))
           (var (l "x" 4)))))))

  ;; $cop = \x -> x
  (nonrec
    (id
      (e "main" "Unary" "$cop")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (var (l "x" 0))))

  ;; $fUCInt = C:UC @Int $cop: thunk (atom $cop)
  (nonrec
    (id
      (e "main" "Unary" "$fUCInt")
      (tcon (e "main" "Unary" "UC") (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (app
      (var (e "main" "Unary" "C:UC"))
      (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      (var (e "main" "Unary" "$cop"))))

  ;; $cop2 = \@b d xs -> xs
  (nonrec
    (id
      (e "main" "Unary" "$cop2")
      (forall
        (tybndr
          (l "b" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow ct many
          (tcon (e "main" "Unary" "UC") (tv (l "b" 0)))
          (arrow tt many
            (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tv (l "b" 0)))
            (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tv (l "b" 0))))))
      lifted
      #f)
    (lam
      ((tybndr
         (l "b" 1)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
       (id (l "d" 2) (tcon (e "main" "Unary" "UC") (tv (l "b" 1))) lifted #f)
       (id
         (l "xs" 3)
         (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tv (l "b" 1)))
         lifted
         #f))
      (var (l "xs" 3))))

  ;; $fUCList = \@b d -> C:UC @[b] ($cop2 @b d): a fun of a pap
  (nonrec
    (id
      (e "main" "Unary" "$fUCList")
      (forall
        (tybndr
          (l "b" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow cc many
          (tcon (e "main" "Unary" "UC") (tv (l "b" 0)))
          (tcon
            (e "main" "Unary" "UC")
            (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tv (l "b" 0))))))
      lifted
      #f)
    (lam
      ((tybndr
         (l "b" 1)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
       (id (l "d" 2) (tcon (e "main" "Unary" "UC") (tv (l "b" 1))) lifted #f))
      (app
        (var (e "main" "Unary" "C:UC"))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tv (l "b" 1))))
        (app (var (e "main" "Unary" "$cop2")) (tyarg (tv (l "b" 1))) (var (l "d" 2))))))

  ;; g = \@a d x -> op @a d (op @a d x): applies of d, slots from op's TYPE
  (nonrec
    (id
      (e "main" "Unary" "g")
      (forall
        (tybndr
          (l "a" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow ct many
          (tcon (e "main" "Unary" "UC") (tv (l "a" 0)))
          (arrow tt many (tv (l "a" 0)) (tv (l "a" 0)))))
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
       (id (l "d" 2) (tcon (e "main" "Unary" "UC") (tv (l "a" 1))) lifted #f)
       (id (l "x" 3) (tv (l "a" 1)) lifted #f))
      (app
        (var (e "main" "Unary" "op"))
        (tyarg (tv (l "a" 1)))
        (var (l "d" 2))
        (app
          (var (e "main" "Unary" "op"))
          (tyarg (tv (l "a" 1)))
          (var (l "d" 2))
          (var (l "x" 3))))))

  ;; h = op @Int $fUCInt: a CAF of $fUCInt
  (nonrec
    (id
      (e "main" "Unary" "h")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (app
      (var (e "main" "Unary" "op"))
      (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      (var (e "main" "Unary" "$fUCInt"))))

  ;; k = \x -> op @Int $fUCInt x
  (nonrec
    (id
      (e "main" "Unary" "k")
      (arrow tt many
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id (l "x" 0) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "main" "Unary" "op"))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (var (e "main" "Unary" "$fUCInt"))
        (var (l "x" 0)))))

  ;; al = \@a d x -> let o = op @a in o d x: op through an alias
  (nonrec
    (id
      (e "main" "Unary" "al")
      (forall
        (tybndr
          (l "a" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow ct many
          (tcon (e "main" "Unary" "UC") (tv (l "a" 0)))
          (arrow tt many (tv (l "a" 0)) (tv (l "a" 0)))))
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
       (id (l "d" 2) (tcon (e "main" "Unary" "UC") (tv (l "a" 1))) lifted #f)
       (id (l "x" 3) (tv (l "a" 1)) lifted #f))
      (let
        (nonrec
          (id
            (l "o" 4)
            (arrow ct many
              (tcon (e "main" "Unary" "UC") (tv (l "a" 1)))
              (arrow tt many (tv (l "a" 1)) (tv (l "a" 1))))
            lifted
            #f)
          (app (var (e "main" "Unary" "op")) (tyarg (tv (l "a" 1)))))
        (app (var (l "o" 4)) (var (l "d" 2)) (var (l "x" 3))))))

  ;; bareCon = \f -> f (C:UC @Int): the eta identity fun
  (nonrec
    (id
      (e "main" "Unary" "bareCon")
      (arrow tt many
        (arrow tt many
          (arrow tt many
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            (tcon
              (e "main" "Unary" "UC")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "f" 0)
         (arrow tt many
           (arrow tt many
             (arrow tt many
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
             (tcon
               (e "main" "Unary" "UC")
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app
        (var (l "f" 0))
        (app
          (var (e "main" "Unary" "C:UC"))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))))

  ;; bareOp = \f -> f (op @Int): a use of op
  (nonrec
    (id
      (e "main" "Unary" "bareOp")
      (arrow tt many
        (arrow tt many
          (arrow ct many
            (tcon
              (e "main" "Unary" "UC")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "f" 0)
         (arrow tt many
           (arrow ct many
             (tcon
               (e "main" "Unary" "UC")
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
             (arrow tt many
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app
        (var (l "f" 0))
        (app
          (var (e "main" "Unary" "op"))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))))

  ;; ext1 = \d -> eop @Int d: an imported unary op, d
  (nonrec
    (id
      (e "main" "Unary" "ext1")
      (arrow ct many
        (tcon
          (e "ghc-internal" "GHC.Internal.Base" "EU")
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
           (e "ghc-internal" "GHC.Internal.Base" "EU")
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Base" "eop"))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (var (l "d" 0)))))

  ;; ext2 = \d x -> eop @Int d x: an apply of d
  (nonrec
    (id
      (e "main" "Unary" "ext2")
      (arrow ct many
        (tcon
          (e "ghc-internal" "GHC.Internal.Base" "EU")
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
           (e "ghc-internal" "GHC.Internal.Base" "EU")
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f)
       (id (l "x" 1) (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")) lifted #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Base" "eop"))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (var (l "d" 0))
        (var (l "x" 1)))))

  ;; ext3 = \d -> en1 @Int d: not unary, an apply of en1
  (nonrec
    (id
      (e "main" "Unary" "ext3")
      (arrow ct many
        (tcon
          (e "ghc-internal" "GHC.Internal.Base" "EN")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
      lifted
      #f)
    (lam
      ((id
         (l "d" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Base" "EN")
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app
        (var (e "ghc-internal" "GHC.Internal.Base" "en1"))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (var (l "d" 0)))))

  ;; dcall = \@b d -> $fUCList @b d: a dfun call
  (nonrec
    (id
      (e "main" "Unary" "dcall")
      (forall
        (tybndr
          (l "b" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow cc many
          (tcon (e "main" "Unary" "UC") (tv (l "b" 0)))
          (tcon
            (e "main" "Unary" "UC")
            (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tv (l "b" 0))))))
      lifted
      #f)
    (lam
      ((tybndr
         (l "b" 1)
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
       (id (l "d" 2) (tcon (e "main" "Unary" "UC") (tv (l "b" 1))) lifted #f))
      (app (var (e "main" "Unary" "$fUCList")) (tyarg (tv (l "b" 1))) (var (l "d" 2)))))

  ;; ec1 = \@a d x -> case d of w { C:UC m -> m x }: w and m aliases of d
  (nonrec
    (id
      (e "main" "Unary" "ec1")
      (forall
        (tybndr
          (l "a" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow ct many
          (tcon (e "main" "Unary" "UC") (tv (l "a" 0)))
          (arrow tt many (tv (l "a" 0)) (tv (l "a" 0)))))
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
       (id (l "d" 2) (tcon (e "main" "Unary" "UC") (tv (l "a" 1))) lifted #f)
       (id (l "x" 3) (tv (l "a" 1)) lifted #f))
      (case
        (var (l "d" 2))
        (id (l "w" 4) (tcon (e "main" "Unary" "UC") (tv (l "a" 1))) lifted #f)
        (tv (l "a" 1))
        ((alt
           (acon (e "main" "Unary" "C:UC"))
           ((id (l "m" 5) (arrow tt many (tv (l "a" 1)) (tv (l "a" 1))) lifted #f))
           (app (var (l "m" 5)) (var (l "x" 3))))))))

  ;; ec2 = \xs -> case $fUCList @Int $fUCInt of w { C:UC m -> m xs }: w a thunk
  (nonrec
    (id
      (e "main" "Unary" "ec2")
      (arrow tt many
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id
         (l "xs" 0)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "List")
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (case
        (app
          (var (e "main" "Unary" "$fUCList"))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (var (e "main" "Unary" "$fUCInt")))
        (id
          (l "w" 1)
          (tcon
            (e "main" "Unary" "UC")
            (tcon
              (e "ghc-internal" "GHC.Internal.Types" "List")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
          lifted
          #f)
        (tcon
          (e "ghc-internal" "GHC.Internal.Types" "List")
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        ((alt
           (acon (e "main" "Unary" "C:UC"))
           ((id
              (l "m" 2)
              (arrow tt many
                (tcon
                  (e "ghc-internal" "GHC.Internal.Types" "List")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
                (tcon
                  (e "ghc-internal" "GHC.Internal.Types" "List")
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
              lifted
              #f))
           (app (var (l "m" 2)) (var (l "xs" 0))))))))

  ;; ec3 = \@a d x -> case d of w { DEFAULT -> x; C:UC m -> m x }: the default goes
  (nonrec
    (id
      (e "main" "Unary" "ec3")
      (forall
        (tybndr
          (l "a" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow ct many
          (tcon (e "main" "Unary" "UC") (tv (l "a" 0)))
          (arrow tt many (tv (l "a" 0)) (tv (l "a" 0)))))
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
       (id (l "d" 2) (tcon (e "main" "Unary" "UC") (tv (l "a" 1))) lifted #f)
       (id (l "x" 3) (tv (l "a" 1)) lifted #f))
      (case
        (var (l "d" 2))
        (id (l "w" 4) (tcon (e "main" "Unary" "UC") (tv (l "a" 1))) lifted #f)
        (tv (l "a" 1))
        ((alt default () (var (l "x" 3)))
         (alt
           (acon (e "main" "Unary" "C:UC"))
           ((id (l "m" 5) (arrow tt many (tv (l "a" 1)) (tv (l "a" 1))) lifted #f))
           (app (var (l "m" 5)) (var (l "x" 3))))))))

  ;; ecD = \@a d -> case d of w { DEFAULT -> w }: generic, forces d
  (nonrec
    (id
      (e "main" "Unary" "ecD")
      (forall
        (tybndr
          (l "a" 0)
          (tcon
            (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
            (tprom
              (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
              (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
        specified
        (arrow cc many
          (tcon (e "main" "Unary" "UC") (tv (l "a" 0)))
          (tcon (e "main" "Unary" "UC") (tv (l "a" 0)))))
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
       (id (l "d" 2) (tcon (e "main" "Unary" "UC") (tv (l "a" 1))) lifted #f))
      (case
        (var (l "d" 2))
        (id (l "w" 3) (tcon (e "main" "Unary" "UC") (tv (l "a" 1))) lifted #f)
        (tcon (e "main" "Unary" "UC") (tv (l "a" 1)))
        ((alt default () (var (l "w" 3)))))))

  ;; sx = C:K @T A: a static con A
  (nonrec
    (id
      (e "main" "Unary" "sx")
      (tcon (e "main" "Unary" "K") (tcon (e "main" "Unary" "T")))
      lifted
      #f)
    (app
      (var (e "main" "Unary" "C:K"))
      (tyarg (tcon (e "main" "Unary" "T")))
      (var (e "main" "Unary" "A"))))

  ;; sy = Q (sx |> co): sx in a strict field, a value
  (nonrec
    (id (e "main" "Unary" "sy") (tcon (e "main" "Unary" "T")) lifted #f)
    (app
      (var (e "main" "Unary" "Q"))
      (cast
        (var (e "main" "Unary" "sx"))
        (co representational
          (tcon (e "main" "Unary" "K") (tcon (e "main" "Unary" "T")))
          (tcon (e "main" "Unary" "T"))))))

  ;; kc = \x -> let f = \y -> y in op @Int (C:UC @Int f) x: f is known, a call
  (nonrec
    (id
      (e "main" "Unary" "kc")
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
        (app
          (var (e "main" "Unary" "op"))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (app
            (var (e "main" "Unary" "C:UC"))
            (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            (var (l "f" 1)))
          (var (l "x" 0))))))

  ;; dl = \d xs -> op @[Int] ($fUCList @Int d) xs: a dict that is no atom, more args
  (nonrec
    (id
      (e "main" "Unary" "dl")
      (arrow ct many
        (tcon (e "main" "Unary" "UC") (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (arrow tt many
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "List")
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "List")
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
      lifted
      #f)
    (lam
      ((id
         (l "d" 0)
         (tcon (e "main" "Unary" "UC") (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f)
       (id
         (l "xs" 1)
         (tcon
           (e "ghc-internal" "GHC.Internal.Types" "List")
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app
        (var (e "main" "Unary" "op"))
        (tyarg
          (tcon
            (e "ghc-internal" "GHC.Internal.Types" "List")
            (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
        (app
          (var (e "main" "Unary" "$fUCList"))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (var (l "d" 0)))
        (var (l "xs" 1)))))

  ;; wc = \f x -> ((C:UC @Int f) |> co) x: a worker with more args, through a cast
  (nonrec
    (id
      (e "main" "Unary" "wc")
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
        (cast
          (app
            (var (e "main" "Unary" "C:UC"))
            (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            (var (l "f" 0)))
          (co representational
            (tcon
              (e "main" "Unary" "UC")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            (arrow tt many
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))))
        (var (l "x" 1)))))

  ;; ch = \d -> ((op @Int) |> co) d: a cast around the op head
  (nonrec
    (id
      (e "main" "Unary" "ch")
      (arrow ct many
        (tcon (e "main" "Unary" "UC") (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id
         (l "d" 0)
         (tcon (e "main" "Unary" "UC") (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app
        (cast
          (app
            (var (e "main" "Unary" "op"))
            (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
          (co representational
            (arrow ct many
              (tcon
                (e "main" "Unary" "UC")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
            (arrow ct many
              (tcon
                (e "main" "Unary" "UC")
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
              (arrow tt many
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))))
        (var (l "d" 0)))))

  ;; ca = \d -> op @Int (d |> co): a cast around the dict
  (nonrec
    (id
      (e "main" "Unary" "ca")
      (arrow ct many
        (tcon (e "main" "Unary" "UC") (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id
         (l "d" 0)
         (tcon (e "main" "Unary" "UC") (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app
        (var (e "main" "Unary" "op"))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (cast
          (var (l "d" 0))
          (co representational
            (tcon
              (e "main" "Unary" "UC")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
            (tcon
              (e "main" "Unary" "UC")
              (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))))))

  ;; nv = \f -> C:V @Int (C:UC @Int f): nested workers
  (nonrec
    (id
      (e "main" "Unary" "nv")
      (arrow tt many
        (arrow tt many
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
          (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (tcon (e "main" "Unary" "V") (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))))
      lifted
      #f)
    (lam
      ((id
         (l "f" 0)
         (arrow tt many
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
           (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
         lifted
         #f))
      (app
        (var (e "main" "Unary" "C:V"))
        (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
        (app
          (var (e "main" "Unary" "C:UC"))
          (tyarg (tcon (e "ghc-internal" "GHC.Internal.Types" "Int")))
          (var (l "f" 0)))))))
