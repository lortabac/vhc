;;; The source of tests/codegen/data.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; Data and static con tops: tests/unit/codegen.ss compiles it with
;;; datalib.vcore, loads both and calls the tops.

(define (prim-name occ) `(e "ghc-internal" "GHC.Internal.Prim" ,occ))
(define (types-name occ) `(e "ghc-internal" "GHC.Internal.Types" ,occ))
(define (prim occ) `(var ,(prim-name occ)))
(define int-t `(tcon ,(prim-name "Int#")))
(define int-box `(tcon ,(types-name "Int")))
(define bool-t `(tcon ,(types-name "Bool")))
(define list-t `(tcon ,(types-name "List") ,int-box))
(define state-t `(tcon ,(prim-name "State#") (tcon ,(prim-name "RealWorld"))))
(define lev-t `(tcon ,(types-name "Levity")))
(define type-lifted
  `(tcon ,(prim-name "TYPE")
         (tprom ,(types-name "BoxedRep") (tprom ,(types-name "Lifted")))))
(define (arr a b) `(arrow tt many ,a ,b))
(define (arrs . ts) (if (null? (cdr ts)) (car ts) (arr (car ts) (apply arrs (cdr ts)))))
(define (me occ) `(e "main" "Data" ,occ))
(define (lib occ) `(e "main" "DataLib" ,occ))
(define (own occ) `(tcon ,(me occ)))
(define p-t `(tcon ,(lib "P")))
(define (top occ) `(var ,(me occ)))
(define (loc occ n) `(var (l ,occ ,n)))
(define (id occ n ty rep) `(id (l ,occ ,n) ,ty ,rep #f))
(define (box-id occ n) (id occ n int-box 'lifted))
(define (int-id occ n) (id occ n int-t 'int))
(define (int n) `(lit (num int ,n)))
(define (boxed n) `(app (var ,(types-name "I#")) ,(int n)))
(define (top-id occ ty) `(id ,(me occ) ,ty lifted #f))
(define (fun occ ty params body) `(nonrec ,(top-id occ ty) (lam ,params ,body)))
(define (top-bind occ ty rhs) `(nonrec ,(top-id occ ty) ,rhs))

;; A con of a data decl of the module: its fields are (type rep
;; strict?), all lifted Int here but Zed's.
(define (field ty rep strict?)
  `(field one ,ty ,rep (srcbang unpnone ,(if strict? 'strstrict 'strnone))
          ,(if strict? 'strict 'lazy) #f))
(define (con occ tag res fields)
  `(con ,(me occ) ,tag () ()
     ,(map (lambda (f) (apply field f)) fields)
     ,res ,(me occ)
     ,(map (lambda (f) `(reparg ,(car f) ,(cadr f) ,(caddr f))) fields)
     #f))
(define (data occ cons) `(data ,(me occ) () ,type-lifted ,cons))
(define lazy-int (list int-box 'lifted #f))

;; case e of b { alts }, the result of type ty.
(define (case-of e b ty alts) `(case ,e ,b ,ty ,alts))
(define (alt occ bs rhs) `(alt (acon ,occ) ,bs ,rhs))
;; case x of v { DEFAULT -> v }: forces x.
(define (force-to x v n) (case-of x (box-id v n) int-box `((alt default () ,(loc v n)))))
(define (cons-of h t) `(app (var ,(types-name ":")) (tyarg ,int-box) ,h ,t))
(define nil-of `(app (var ,(types-name "[]")) (tyarg ,int-box)))
(define (tag-fun occ ty)
  (fun occ (arr ty int-t) (list (id "x" 0 ty 'lifted))
       `(app ,(prim "dataToTagSmall#") (tyarg (tprom ,(types-name "Lifted"))) (tyarg ,ty)
             ,(loc "x" 0))))
(define (fs n) (map (lambda (i) (string-append "f" (number->string i))) (iota n)))
;; k, k + 1, … : n serials.
(define (from k n) (map (lambda (i) (+ k i)) (iota n)))

`((vhc-core 2)
  (header "main" "Data" (flags 1 () ())
          ((dep "main" "DataLib") (dep "main" "Probe")) () #t)
  ;; data Color = Red | Green | Blue: an enum
  ,(data "Color" (list (con "Red" 1 (own "Color") '()) (con "Green" 2 (own "Color") '())
                       (con "Blue" 3 (own "Color") '())))
  ;; data Mix = M0 | M1 !Int | M2 Int Int: mixed, two records
  ,(data "Mix" (list (con "M0" 1 (own "Mix") '())
                     (con "M1" 2 (own "Mix") (list (list int-box 'lifted #t)))
                     (con "M2" 3 (own "Mix") (list lazy-int lazy-int))))
  ;; data Opt = None | Some Int: Maybe-like
  ,(data "Opt" (list (con "None" 1 (own "Opt") '())
                     (con "Some" 2 (own "Opt") (list lazy-int))))
  ;; data P2 = P2 Int Int: one record con
  ,(data "P2" (list (con "P2" 1 (own "P2") (list lazy-int lazy-int))))
  ;; data T64 = T64 Int … Int: 64 fields
  ,(data "T64" (list (con "T64" 1 (own "T64") (make-list 64 lazy-int))))
  ;; data Zed = Zed (State# RealWorld): its only field is zero, so it is a tag
  ,(data "Zed" (list (con "Zed" 1 (own "Zed") (list (list state-t 'zero #f)))))
  (extid ,(prim-name "+#") ,(arrs int-t int-t int-t) lifted primop)
  (extid ,(prim-name "-#") ,(arrs int-t int-t int-t) lifted primop)
  (extid ,(prim-name "dataToTagSmall#")
    (forall (tybndr (l "l" 0) ,lev-t) inferred
      (forall (tybndr (l "a" 1) (tcon ,(prim-name "TYPE")
                                      (tprom ,(types-name "BoxedRep") (tv (l "l" 0)))))
        specified
        ,(arr '(tv (l "a" 1)) int-t)))
    lifted primop)
  (extid ,(prim-name "realWorld#") ,state-t zero vanilla)
  (extid ,(types-name ":")
    (forall (tybndr (l "a" 0) ,type-lifted) specified
      ,(arrs '(tv (l "a" 0)) `(tcon ,(types-name "List") (tv (l "a" 0)))
             `(tcon ,(types-name "List") (tv (l "a" 0)))))
    lifted worker)
  (extid ,(types-name "False") ,bool-t lifted worker)
  (extid ,(types-name "I#") ,(arr int-t int-box) lifted worker)
  (extid ,(types-name "True") ,bool-t lifted worker)
  (extid ,(types-name "[]")
    (forall (tybndr (l "a" 0) ,type-lifted) specified
      (tcon ,(types-name "List") (tv (l "a" 0))))
    lifted worker)
  (extid ,(lib "P") ,(arrs int-box int-box p-t) lifted worker)
  ;; A fun of a module that is never loaded: the test defines it.
  (extid (e "main" "Probe" "tick") ,(arrs state-t int-t int-t) lifted vanilla)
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
    (data ,(types-name "Bool") () ,type-lifted
      ((con ,(types-name "False") 1 () () () ,bool-t ,(types-name "False") () #f)
       (con ,(types-name "True") 2 () () () ,bool-t ,(types-name "True") () #f))))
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
      (e "ghc-internal" "GHC.Internal.Prim" "Double#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom (e "ghc-internal" "GHC.Internal.Types" "DoubleRep")))))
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
      (e "ghc-internal" "GHC.Internal.Prim" "ByteArray#")
      ()
      (tcon
        (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
        (tprom
          (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted"))))))
  (extdecl
    (prim
      (e "ghc-internal" "GHC.Internal.Prim" "MutableByteArray#")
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
          (tprom (e "ghc-internal" "GHC.Internal.Types" "Unlifted"))))))
  (extdecl
    (data ,(lib "P") () ,type-lifted
      ((con ,(lib "P") 1 () ()
         ((field one ,int-box lifted (srcbang unpnone strnone) lazy #f)
          (field one ,int-box lifted (srcbang unpnone strnone) lazy #f))
         ,p-t ,(lib "P")
         ((reparg ,int-box lifted #f) (reparg ,int-box lifted #f))
         #f))))

  ;; isSome = \o -> case o of w { None -> 0#; Some x -> 1# }
  ,(fun "isSome" (arr (own "Opt") int-t) (list (id "o" 0 (own "Opt") 'lifted))
        (case-of (loc "o" 0) (id "w" 1 (own "Opt") 'lifted) int-t
                 `(,(alt (me "None") '() (int 0))
                   ,(alt (me "Some") (list (box-id "x" 2)) (int 1)))))

  ;; fromOpt = \d o -> case o of w { None -> d; Some x -> x }
  ,(fun "fromOpt" (arrs int-box (own "Opt") int-box)
        (list (box-id "d" 0) (id "o" 1 (own "Opt") 'lifted))
        (case-of (loc "o" 1) (id "w" 2 (own "Opt") 'lifted) int-box
                 `(,(alt (me "None") '() (loc "d" 0))
                   ,(alt (me "Some") (list (box-id "x" 3)) (loc "x" 3)))))

  ;; forceSome = \o -> case o of w { None -> I# 0#; Some x -> case x of v
  ;; { DEFAULT -> v } }: forces the field, so it is written back
  ,(fun "forceSome" (arr (own "Opt") int-box) (list (id "o" 0 (own "Opt") 'lifted))
        (case-of (loc "o" 0) (id "w" 1 (own "Opt") 'lifted) int-box
                 `(,(alt (me "None") '() (boxed 0))
                   ,(alt (me "Some") (list (box-id "x" 2))
                         (force-to (loc "x" 2) "v" 3)))))

  ;; mkSome = \x -> Some x
  ,(fun "mkSome" (arr int-box (own "Opt")) (list (box-id "x" 0))
        `(app (var ,(me "Some")) ,(loc "x" 0)))

  ;; color = \c -> case c of w { Red -> 10#; Green -> 20#; Blue -> 30# }
  ,(fun "color" (arr (own "Color") int-t) (list (id "c" 0 (own "Color") 'lifted))
        (case-of (loc "c" 0) (id "w" 1 (own "Color") 'lifted) int-t
                 `(,(alt (me "Red") '() (int 10)) ,(alt (me "Green") '() (int 20))
                   ,(alt (me "Blue") '() (int 30)))))

  ;; mix = \m -> case m of w { M0 -> I# 0#; M1 x -> x; M2 a b -> b }
  ,(fun "mix" (arr (own "Mix") int-box) (list (id "m" 0 (own "Mix") 'lifted))
        (case-of (loc "m" 0) (id "w" 1 (own "Mix") 'lifted) int-box
                 `(,(alt (me "M0") '() (boxed 0))
                   ,(alt (me "M1") (list (box-id "x" 2)) (loc "x" 2))
                   ,(alt (me "M2") (list (box-id "a" 3) (box-id "b" 4)) (loc "b" 4)))))

  ;; mkM0 = \n -> M0
  ,(fun "mkM0" (arr int-t (own "Mix")) (list (int-id "n" 0)) `(var ,(me "M0")))

  ;; mkM1 = \x -> case x of v { DEFAULT -> M1 v }: a strict field
  ,(fun "mkM1" (arr int-box (own "Mix")) (list (box-id "x" 0))
        (case-of (loc "x" 0) (box-id "v" 1) (own "Mix")
                 `((alt default () (app (var ,(me "M1")) ,(loc "v" 1))))))

  ;; mkM2 = \a b -> M2 a b
  ,(fun "mkM2" (arrs int-box int-box (own "Mix")) (list (box-id "a" 0) (box-id "b" 1))
        `(app (var ,(me "M2")) ,(loc "a" 0) ,(loc "b" 1)))

  ;; mkZed = \n -> Zed realWorld#
  ,(fun "mkZed" (arr int-t (own "Zed")) (list (int-id "n" 0))
        `(app (var ,(me "Zed")) ,(prim "realWorld#")))

  ;; fstP2 = \p -> case p of w { P2 a b -> case a of v { DEFAULT -> v } }:
  ;; a is written back, b is not forced
  ,(fun "fstP2" (arr (own "P2") int-box) (list (id "p" 0 (own "P2") 'lifted))
        (case-of (loc "p" 0) (id "w" 1 (own "P2") 'lifted) int-box
                 `(,(alt (me "P2") (list (box-id "a" 2) (box-id "b" 3))
                         (force-to (loc "a" 2) "v" 4)))))

  ;; lazyFst = \p -> case p of w { P2 a b -> let t = case a of v
  ;; { DEFAULT -> v } in Some t }: a is forced in the thunk t, so no
  ;; write-back
  ,(fun "lazyFst" (arr (own "P2") (own "Opt")) (list (id "p" 0 (own "P2") 'lifted))
        (case-of (loc "p" 0) (id "w" 1 (own "P2") 'lifted) (own "Opt")
                 `(,(alt (me "P2") (list (box-id "a" 2) (box-id "b" 3))
                         `(let (nonrec ,(box-id "t" 4) ,(force-to (loc "a" 2) "v" 5))
                            (app (var ,(me "Some")) ,(loc "t" 4)))))))

  ;; headForce = \xs -> case xs of w { [] -> I# 0#; h : t -> case h of v
  ;; { DEFAULT -> v } }: the car is written back
  ,(fun "headForce" (arr list-t int-box) (list (id "xs" 0 list-t 'lifted))
        (case-of (loc "xs" 0) (id "w" 1 list-t 'lifted) int-box
                 `(,(alt (types-name "[]") '() (boxed 0))
                   ,(alt (types-name ":") (list (box-id "h" 2) (id "t" 3 list-t 'lifted))
                         (force-to (loc "h" 2) "v" 4)))))

  ;; sumTake = \n xs -> case n of w { DEFAULT -> case xs of ys { [] -> 0#;
  ;;   y : r -> case y of y1 { I# k -> k +# sumTake (n -# 1#) r } }; 0# -> 0# }
  ,(let* ([rest `(app ,(top "sumTake") (app ,(prim "-#") ,(loc "n" 0) ,(int 1))
                     ,(loc "r" 5))]
          [y-alt (alt (types-name "I#") (list (int-id "k" 7))
                      `(app ,(prim "+#") ,(loc "k" 7) ,rest))]
          [cons-alt (alt (types-name ":") (list (box-id "y" 4) (id "r" 5 list-t 'lifted))
                         (case-of (loc "y" 4) (box-id "y1" 6) int-t (list y-alt)))])
     (fun "sumTake" (arrs int-t list-t int-t)
          (list (int-id "n" 0) (id "xs" 1 list-t 'lifted))
          (case-of (loc "n" 0) (int-id "w" 2) int-t
                   `((alt default ()
                       ,(case-of (loc "xs" 1) (id "ys" 3 list-t 'lifted) int-t
                                 `(,(alt (types-name "[]") '() (int 0)) ,cons-alt)))
                     (alt (alit (num int 0)) () ,(int 0))))))

  ;; cyc = \n -> let rec xs = I# 1# : xs in sumTake n xs: a cons patched
  ;; with set-cdr!
  ,(fun "cyc" (arr int-t int-t) (list (int-id "n" 0))
        `(let (rec (def ,(id "xs" 1 list-t 'lifted) ,(cons-of (boxed 1) (loc "xs" 1))))
           (app ,(top "sumTake") ,(loc "n" 0) ,(loc "xs" 1))))

  ;; cycList = \n -> let rec xs = I# 1# : xs in xs
  ,(fun "cycList" (arr int-t list-t) (list (int-id "n" 0))
        `(let (rec (def ,(id "xs" 1 list-t 'lifted) ,(cons-of (boxed 1) (loc "xs" 1))))
           ,(loc "xs" 1)))

  ;; notB = \b -> case b of w { False -> True; True -> False }: an
  ;; imported enum
  ,(fun "notB" (arr bool-t bool-t) (list (id "b" 0 bool-t 'lifted))
        (case-of (loc "b" 0) (id "w" 1 bool-t 'lifted) bool-t
                 `(,(alt (types-name "False") '() `(var ,(types-name "True")))
                   ,(alt (types-name "True") '() `(var ,(types-name "False"))))))

  ;; mk64 = \a b -> T64 a … a b
  ,(fun "mk64" (arrs int-box int-box (own "T64")) (list (box-id "a" 0) (box-id "b" 1))
        `(app (var ,(me "T64")) ,@(make-list 63 (loc "a" 0)) ,(loc "b" 1)))

  ;; get0 = \t -> case t of w { T64 f0 … f63 -> f0 }
  ,(fun "get0" (arr (own "T64") int-box) (list (id "t" 0 (own "T64") 'lifted))
        (case-of (loc "t" 0) (id "w" 1 (own "T64") 'lifted) int-box
                 `(,(alt (me "T64") (map box-id (fs 64) (from 2 64)) (loc "f0" 2)))))

  ;; get63 = \t -> case t of w { T64 f0 … f63 -> f63 }
  ,(fun "get63" (arr (own "T64") int-box) (list (id "t" 0 (own "T64") 'lifted))
        (case-of (loc "t" 0) (id "w" 1 (own "T64") 'lifted) int-box
                 `(,(alt (me "T64") (map box-id (fs 64) (from 2 64)) (loc "f63" 65)))))

  ;; mkP = \a b -> DataLib.P a b: a con of another module
  ,(fun "mkP" (arrs int-box int-box p-t) (list (box-id "a" 0) (box-id "b" 1))
        `(app (var ,(lib "P")) ,(loc "a" 0) ,(loc "b" 1)))

  ;; tagT = \x -> dataToTagSmall# @Lifted @T x, for each kind of type
  ,(tag-fun "tagColor" (own "Color"))
  ,(tag-fun "tagMix" (own "Mix"))
  ,(tag-fun "tagZed" (own "Zed"))
  ,(tag-fun "tagT64" (own "T64"))
  ,(tag-fun "tagList" list-t)
  ,(tag-fun "tagBool" bool-t)
  ,(tag-fun "tagP" p-t)

  ;; Static con tops, built at load (Note [Static cons]).
  ;; pf = P2 one two: both fields name later con tops, so 0 and patches
  ,(top-bind "pf" (own "P2") `(app (var ,(me "P2")) ,(top "one") ,(top "two")))
  ;; sm = M1 two: a strict field, so two is built first
  ,(top-bind "sm" (own "Mix") `(app (var ,(me "M1")) ,(top "two")))
  ;; rec { xs = one : xs }: a self-cycle; one comes later, so set-car!
  ;; and set-cdr! at load
  (rec (def ,(top-id "xs" list-t) ,(cons-of (top "one") (top "xs"))))
  ;; two = I# 2#; one = I# 1#: box cons, the fixnums
  ,(top-bind "two" int-box (boxed 2))
  ,(top-bind "one" int-box (boxed 1))
  ;; takeXs = \n -> sumTake n xs: the static cycle consumed
  ,(fun "takeXs" (arr int-t int-t) (list (int-id "n" 0))
        `(app ,(top "sumTake") ,(loc "n" 0) ,(top "xs")))

  ;; A long lazy list, for the constant-memory test. Each element
  ;; calls Probe.tick, which the test defines.
  ;; from = \i n -> case n of w { 0# -> []; DEFAULT -> I# (tick
  ;;   realWorld# i) : from (i +# 1#) (n -# 1#) }
  ,(fun "from" (arrs int-t int-t list-t) (list (int-id "i" 0) (int-id "n" 1))
        (case-of (loc "n" 1) (int-id "w" 2) list-t
                 `((alt default ()
                     ,(cons-of `(app (var ,(types-name "I#"))
                                     (app (var (e "main" "Probe" "tick"))
                                          ,(prim "realWorld#") ,(loc "i" 0)))
                               `(app ,(top "from")
                                     (app ,(prim "+#") ,(loc "i" 0) ,(int 1))
                                     (app ,(prim "-#") ,(loc "n" 1) ,(int 1)))))
                   (alt (alit (num int 0)) () ,nil-of))))
  ;; go = \acc xs -> case xs of ys { [] -> acc; y : r -> case y of y1
  ;;   { I# k -> go (acc +# k) r } }: a strict sum, a tail call
  ,(let* ([y-alt (alt (types-name "I#") (list (int-id "k" 6))
                      `(app ,(top "go") (app ,(prim "+#") ,(loc "acc" 0) ,(loc "k" 6))
                            ,(loc "r" 4)))]
          [cons-alt (alt (types-name ":") (list (box-id "y" 3) (id "r" 4 list-t 'lifted))
                         (case-of (loc "y" 3) (box-id "y1" 5) int-t (list y-alt)))])
     (fun "go" (arrs int-t list-t int-t)
          (list (int-id "acc" 0) (id "xs" 1 list-t 'lifted))
          (case-of (loc "xs" 1) (id "ys" 2 list-t 'lifted) int-t
                   `(,(alt (types-name "[]") '() (loc "acc" 0)) ,cons-alt))))
  ;; sumFrom = \n -> go 0# (from 0# n): the list lives in no variable
  ,(fun "sumFrom" (arr int-t int-t) (list (int-id "n" 0))
        `(app ,(top "go") ,(int 0) (app ,(top "from") ,(int 0) ,(loc "n" 0))))
  ;; keep = \n -> let xs = from 0# n in case go 0# xs of r { DEFAULT ->
  ;;   go r xs }: xs keeps the head while the first go runs (the
  ;;   negative control)
  ,(fun "keep" (arr int-t int-t) (list (int-id "n" 0))
        `(let (nonrec ,(id "xs" 1 list-t 'lifted)
                      (app ,(top "from") ,(int 0) ,(loc "n" 0)))
           ,(case-of `(app ,(top "go") ,(int 0) ,(loc "xs" 1)) (int-id "r" 2) int-t
                     `((alt default () (app ,(top "go") ,(loc "r" 2) ,(loc "xs" 1)))))))
  ;; viaThunk = \n -> let xs = from 0# n in let t = I# (go n xs) in
  ;;   case t of v { I# r -> r }: xs is slot 2 of the thunk t, so only
  ;;   the slot clear lets go of the head while go runs
  ,(fun "viaThunk" (arr int-t int-t) (list (int-id "n" 0))
        `(let (nonrec ,(id "xs" 1 list-t 'lifted)
                      (app ,(top "from") ,(int 0) ,(loc "n" 0)))
           (let (nonrec ,(box-id "t" 2)
                        (app (var ,(types-name "I#"))
                             (app ,(top "go") ,(loc "n" 0) ,(loc "xs" 1))))
             ,(case-of (loc "t" 2) (box-id "v" 3) int-t
                       `(,(alt (types-name "I#") (list (int-id "r" 4)) (loc "r" 4))))))))
