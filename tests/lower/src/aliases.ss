;;; The source of tests/lower/aliases.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; Own alias tops (S06.T01e): a call of one in the module calls its
;;; target (Note [Alias tops] in (vhc backend lower-env)). Lowered
;;; against all-caf stubs, so an imported target stays an apply.

(define (prim-name occ) `(e "ghc-internal" "GHC.Internal.Prim" ,occ))
(define (types-name occ) `(e "ghc-internal" "GHC.Internal.Types" ,occ))
(define int-t `(tcon ,(prim-name "Int#")))
(define int-box `(tcon ,(types-name "Int")))
(define type-lifted
  `(tcon ,(prim-name "TYPE")
         (tprom ,(types-name "BoxedRep") (tprom ,(types-name "Lifted")))))
(define constraint-lifted
  `(tcon ,(prim-name "CONSTRAINT")
         (tprom ,(types-name "BoxedRep") (tprom ,(types-name "Lifted")))))
(define (arr a b) `(arrow tt many ,a ,b))
(define (arrs . ts) (if (null? (cdr ts)) (car ts) (arr (car ts) (apply arrs (cdr ts)))))
(define box-fun (arr int-box int-box))
(define int-fun (arr int-t int-t))
(define box2 (arrs int-box int-box int-box))
(define (loc occ n) `(var (l ,occ ,n)))
(define (id occ n ty) `(id (l ,occ ,n) ,ty lifted #f))
(define (box-id occ n) (id occ n int-box))
(define (int n) `(lit (num int ,n)))
(define (boxed e) `(app (var ,(types-name "I#")) ,e))
(define (me occ) `(e "main" "Aliases" ,occ))
(define (own occ) `(var ,(me occ)))
(define (top-id occ ty) `(id ,(me occ) ,ty lifted #f))
(define (fun occ ty params body) `(nonrec ,(top-id occ ty) (lam ,params ,body)))
(define (alias occ ty rhs) `(nonrec ,(top-id occ ty) ,rhs))
(define (app f . args) `(app ,f ,@args))
(define (ty-app f t) `(app ,f (tyarg ,t)))
(define (co from to) `(co representational ,from ,to))
(define tv-a '(tv (l "a" 0)))
(define (uc-t t) `(tcon ,(me "UC") ,t))
;; C:UC @t arg
(define (uc-con t arg) `(app (var ,(me "C:UC")) (tyarg ,t) ,arg))
;; forall a. UC a => a -> a, the type of op
(define op-t
  `(forall (tybndr (l "a" 0) ,type-lifted) specified
     (arrow ct many ,(uc-t tv-a) ,(arr tv-a tv-a))))

`((vhc-core 2)
  (header "main" "Aliases" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Base")) () #t)
  ;; class UC a where op :: a -> a (unary)
  (class ,(me "UC") ((tcb (tybndr (l "a" 0) ,type-lifted) anon)) ,constraint-lifted 0
    (con ,(me "C:UC") 1 () ()
      ((field many ,(arr tv-a tv-a) lifted (srcbang unpnone strnone) lazy #f))
      ,(uc-t tv-a) ,(me "C:UC") ((reparg ,(arr tv-a tv-a) lifted #f)) #f)
    #t)
  (extid (e "ghc-internal" "GHC.Internal.Base" "const")
    (forall (tybndr (l "a" 0) ,type-lifted) specified
      (forall (tybndr (l "b" 1) ,type-lifted) specified
        ,(arrs tv-a '(tv (l "b" 1)) tv-a)))
    lifted vanilla)
  (extid (e "ghc-internal" "GHC.Internal.Base" "id")
    (forall (tybndr (l "a" 0) ,type-lifted) specified ,(arr tv-a tv-a))
    lifted vanilla)
  (extid ,(prim-name "+#") ,(arrs int-t int-t int-t) lifted primop)
  (extid ,(types-name "I#") ,(arr int-t int-box) lifted worker)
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
  (dictsel ,(me "op") ,(me "UC") 0)

  ;; f2 = \x y -> x: a fun 2
  ,(fun "f2" box2 (list (box-id "x" 0) (box-id "y" 1)) (loc "x" 0))
  ;; a1 = f2: an alias
  ,(alias "a1" box2 (own "f2"))
  ;; c1 = \x -> a1 x x: call f2
  ,(fun "c1" box-fun (list (box-id "x" 0)) (app (own "a1") (loc "x" 0) (loc "x" 0)))
  ;; c2 = \x -> a1 x: a pap of f2
  ,(fun "c2" (arr int-box box-fun) (list (box-id "x" 0)) (app (own "a1") (loc "x" 0)))
  ;; g1 = \x -> f2 x: a fun 1 that returns a fun
  ,(fun "g1" box2 (list (box-id "x" 0)) (app (own "f2") (loc "x" 0)))
  ;; a7 = g1; c4 = \x y -> a7 x y: call g1 x, then an apply
  ,(alias "a7" box2 (own "g1"))
  ,(fun "c4" box2 (list (box-id "x" 0) (box-id "y" 1))
        (app (own "a7") (loc "x" 0) (loc "y" 1)))
  ;; a2 = a1; c3 = \x -> a2 x x: a chain, call f2
  ,(alias "a2" box2 (own "a1"))
  ,(fun "c3" box-fun (list (box-id "x" 0)) (app (own "a2") (loc "x" 0) (loc "x" 0)))
  ;; idp = \@a x -> x
  (nonrec ,(top-id "idp"
                   `(forall (tybndr (l "a" 0) ,type-lifted) specified ,(arr tv-a tv-a)))
    (lam ((tybndr (l "a" 1) ,type-lifted) (id (l "x" 2) (tv (l "a" 1)) lifted #f))
      (var (l "x" 2))))
  ;; a3 = idp @Int; c5 = \x -> a3 x: a type app, call idp
  ,(alias "a3" box-fun (ty-app (own "idp") int-box))
  ,(fun "c5" box-fun (list (box-id "x" 0)) (app (own "a3") (loc "x" 0)))
  ;; a3c = idp @Int |> co; c5c = \x -> a3c x: a cast too, call idp
  ,(alias "a3c" box-fun `(cast ,(ty-app (own "idp") int-box) ,(co box-fun box-fun)))
  ,(fun "c5c" box-fun (list (box-id "x" 0)) (app (own "a3c") (loc "x" 0)))
  ;; idI = \x -> x
  ,(fun "idI" box-fun (list (box-id "x" 0)) (loc "x" 0))
  ;; a4 = C:UC @Int (idI |> co); c6 = \x -> (a4 |> co) x: an erased
  ;; worker, call idI
  ,(alias "a4" (uc-t int-box)
          (uc-con int-box `(cast ,(own "idI") ,(co box-fun box-fun))))
  ,(fun "c6" box-fun (list (box-id "x" 0))
        (app `(cast ,(own "a4") ,(co (uc-t int-box) box-fun)) (loc "x" 0)))
  ;; an = C:UC @Int; cn = \f -> an f: a bare worker is no alias, an
  ;; apply of an
  ,(alias "an" (arr box-fun (uc-t int-box)) (ty-app `(var ,(me "C:UC")) int-box))
  ,(fun "cn" (arr box-fun (uc-t int-box)) (list (id "f" 0 box-fun))
        (app (own "an") (loc "f" 0)))
  ;; b1 = b2; b2 = b1; c8 = \x -> b1 x: a cycle, an apply of b1
  (rec (def ,(top-id "b1" box-fun) ,(own "b2"))
       (def ,(top-id "b2" box-fun) ,(own "b1")))
  ,(fun "c8" box-fun (list (box-id "x" 0)) (app (own "b1") (loc "x" 0)))
  ;; b3 = b1: a chain into a cycle, no target
  ,(alias "b3" box-fun (own "b1"))
  ;; s = s; c9 = \x -> s x: an apply of s
  (rec (def ,(top-id "s" box-fun) ,(own "s")))
  ,(fun "c9" box-fun (list (box-id "x" 0)) (app (own "s") (loc "x" 0)))
  ;; k = g1 (I# 1#): a CAF that does work. a5 = k; c10 = \x -> a5 x:
  ;; an apply of k, so k is still shared
  ,(alias "k" box-fun (app (own "g1") (boxed (int 1))))
  ,(alias "a5" box-fun (own "k"))
  ,(fun "c10" box-fun (list (box-id "x" 0)) (app (own "a5") (loc "x" 0)))
  ;; a6 = const @Int @Int; c11 = \x -> a6 x x: an apply of const (a
  ;; caf stub)
  ,(alias "a6" box2 (app `(var (e "ghc-internal" "GHC.Internal.Base" "const"))
                         `(tyarg ,int-box) `(tyarg ,int-box)))
  ,(fun "c11" box-fun (list (box-id "x" 0)) (app (own "a6") (loc "x" 0) (loc "x" 0)))
  ;; aj = I#; cj = \n -> aj n: a worker is no target, an apply of aj
  ,(alias "aj" (arr int-t int-box) `(var ,(types-name "I#")))
  ,(fun "cj" (arr int-t int-box) (list `(id (l "n" 0) ,int-t int #f))
        (app (own "aj") (loc "n" 0)))
  ;; ap = (+#); cp = \x y -> ap x y: a primop is no target, an apply
  ;; of ap
  ,(alias "ap" (arrs int-t int-t int-t) `(var ,(prim-name "+#")))
  ,(fun "cp" (arrs int-t int-t int-t)
        (list `(id (l "x" 0) ,int-t int #f) `(id (l "y" 1) ,int-t int #f))
        (app (own "ap") (loc "x" 0) (loc "y" 1)))
  ;; c12 = \x -> let h = a1 x in h x: h a pap value of f2
  ,(fun "c12" box-fun (list (box-id "x" 0))
        `(let (nonrec ,(id "h" 1 box-fun) ,(app (own "a1") (loc "x" 0)))
           ,(app (loc "h" 1) (loc "x" 0))))
  ;; c13 = \x -> let y = a1 in y x x: a local alias of a1, call f2
  ,(fun "c13" box-fun (list (box-id "x" 0))
        `(let (nonrec ,(id "y" 1 box2) ,(own "a1"))
           ,(app (loc "y" 1) (loc "x" 0) (loc "x" 0))))
  ;; c14 = \g -> g a1: an atom use still names a1
  ,(fun "c14" (arr (arr box2 int-box) int-box) (list (id "g" 0 (arr box2 int-box)))
        (app (loc "g" 0) (own "a1")))
  ;; op = \@a d -> op @a d: the own selector
  (nonrec ,(top-id "op" op-t)
    (lam ((tybndr (l "a" 1) ,type-lifted)
          (id (l "d" 2) ,(uc-t '(tv (l "a" 1))) lifted #f))
      (app ,(own "op") (tyarg (tv (l "a" 1))) (var (l "d" 2)))))
  ;; $cop = \x -> x; $fUCInt = C:UC @Int $cop: an alias of $cop
  ,(fun "$cop" box-fun (list (box-id "x" 0)) (loc "x" 0))
  ,(alias "$fUCInt" (uc-t int-box) (uc-con int-box (own "$cop")))
  ;; myop = op: an alias of a unary op
  ,(alias "myop" op-t (own "op"))
  ;; um = \x -> myop @Int $fUCInt x: the op, then the dict: call $cop
  ,(fun "um" box-fun (list (box-id "x" 0))
        (app (own "myop") `(tyarg ,int-box) (own "$fUCInt") (loc "x" 0)))
  ;; us = \d -> myop @Int d: d
  ,(fun "us" (arr (uc-t int-box) (uc-t int-box)) (list (id "d" 0 (uc-t int-box)))
        (app (own "myop") `(tyarg ,int-box) (loc "d" 0)))
  ;; $copP = \@b y -> y; $fUCP = C:UC @(Int# -> Int#) ($copP @(Int# -> Int#))
  (nonrec ,(top-id "$copP" `(forall (tybndr (l "b" 0) ,type-lifted) specified
                              ,(arr '(tv (l "b" 0)) '(tv (l "b" 0)))))
    (lam ((tybndr (l "b" 1) ,type-lifted) (id (l "y" 2) (tv (l "b" 1)) lifted #f))
      (var (l "y" 2))))
  ,(alias "$fUCP" (uc-t int-fun)
          (uc-con int-fun (ty-app (own "$copP") int-fun)))
  ;; uo = \g x -> op @(Int# -> Int#) $fUCP g (let y = x +# 1# in y):
  ;; call $copP g, then an apply; the Int# arg's slot is op's, not
  ;; $copP's (a tv there)
  ,(fun "uo" (arrs int-fun int-t int-t)
        (list (id "g" 0 int-fun) `(id (l "x" 1) ,int-t int #f))
        (app (own "op") `(tyarg ,int-fun) (own "$fUCP") (loc "g" 0)
             `(let (nonrec (id (l "y" 2) ,int-t int #f)
                           ,(app `(var ,(prim-name "+#")) (loc "x" 1) (int 1)))
                (var (l "y" 2)))))
  ;; $ccop = k; $fUCK = C:UC @Int $ccop; uk = \x -> op @Int $fUCK x:
  ;; the dict's target is the CAF k, an apply of k
  ,(alias "$ccop" box-fun (own "k"))
  ,(alias "$fUCK" (uc-t int-box) (uc-con int-box (own "$ccop")))
  ,(fun "uk" box-fun (list (box-id "x" 0))
        (app (own "op") `(tyarg ,int-box) (own "$fUCK") (loc "x" 0)))
  ;; $fUCI = C:UC @Int (id @Int); ui = \x -> op @Int $fUCI x: an
  ;; imported target (a caf stub), an apply of id
  ,(alias "$fUCI" (uc-t int-box)
          (uc-con int-box
                  (ty-app `(var (e "ghc-internal" "GHC.Internal.Base" "id")) int-box)))
  ,(fun "ui" box-fun (list (box-id "x" 0))
        (app (own "op") `(tyarg ,int-box) (own "$fUCI") (loc "x" 0)))
  ;; ul = \x -> let d = $fUCInt in op @Int d x: a local alias of the
  ;; dict, call $cop
  ,(fun "ul" box-fun (list (box-id "x" 0))
        `(let (nonrec ,(id "d" 1 (uc-t int-box)) ,(own "$fUCInt"))
           ,(app (own "op") `(tyarg ,int-box) (loc "d" 1) (loc "x" 0)))))
