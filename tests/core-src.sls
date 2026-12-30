;;; Helpers for the hand-written Core sources of tests/run/core (make
;;; gen-vcore-fixtures runs them through tools/vcore-build.ss). Names,
;;; types, exprs and decls as datums, and the small ghc-internal
;;; modules the programs link against: their decls for their own
;;; sources, and the same decls as extdecls for the importers, so the
;;; two always agree.
(library (tests core-src)
  (export
    ;; Names
    prim-name types-name tuple-name main-name
    ;; Types
    tv forall arr arrs prim-t prom
    lifted-rr unlifted-rr int-rr addr-rr int32-rr zero-rr type-lifted constraint-lifted
    int-u char-u int-t char-t bool-t list-t tup2-t state-t mba-t utup2-t utup3-t
    utup4-t utup2-rr mvar-t tvar-t thread-t weak-t sptr-t prompt-tag-t
    ;; Binders and exprs
    id tybndr loc gvar app lam tyarg int lit-char case-of alt-con alt-int alt-default
    let-in letrec-in top-bind top-rec
    boxed chr true false cons-of nil-of list-of string-of tup2
    ;; Decls
    tcb con data enum-data
    ;; Extids and extdecls
    ghc-extids ghc-extdecls vanilla-extid worker-extid sorted-extids sorted-extdecls
    as-extdecls
    ;; GHC.Internal.Prim, Types and Tuple
    prim-decls types-decls tuple-decls
    ;; Static pointers (tests/run/core/static)
    addr-t word64-u int32-u sp-name sp-t info-t loc-t
    static-prim-decls staticptr-decls static-extdecls
    ;; Main programs (tests/run/core/main)
    exc-name th-name unit-t exc-t dict-t buf-t lifted-lev
    exception-decls tophandler-decls main-extdecls io-of io-res-of io-unit prim solo-st-t
    fresh! io-top! io-top-rec! bind-io then-io then-st then-void io-lam ret-unit str-lit
    ccall put-buf raise-io catch-io error-msg exit-fail
    main-module main-top run-main-top
    ;; FFI wrappers (tests/run/core/main/ffi-*)
    io-tc-t dyn-ccall safe-ccall new-wrapper ffi-main-module)
  (import (chezscheme))

  ;;; Names

  (define (prim-name occ) `(e "ghc-internal" "GHC.Internal.Prim" ,occ))
  (define (types-name occ) `(e "ghc-internal" "GHC.Internal.Types" ,occ))
  (define (tuple-name occ) `(e "ghc-internal" "GHC.Internal.Tuple" ,occ))
  (define (main-name m occ) `(e "main" ,m ,occ))

  ;;; Types

  (define (tv occ n) `(tv (l ,occ ,n)))
  ;; forall (occ_n :: kind). body
  (define (forall occ n kind body) `(forall (tybndr (l ,occ ,n) ,kind) specified ,body))
  (define (arr a b) `(arrow tt many ,a ,b))
  ;; a -> b -> ... -> r
  (define (arrs . ts) (if (null? (cdr ts)) (car ts) (arr (car ts) (apply arrs (cdr ts)))))
  (define (prim-t occ . args) `(tcon ,(prim-name occ) ,@args))
  (define (types-t occ . args) `(tcon ,(types-name occ) ,@args))
  (define (prom occ . args) `(tprom ,(types-name occ) ,@args))

  ;; RuntimeReps
  (define lifted-rr (prom "BoxedRep" (prom "Lifted")))
  (define unlifted-rr (prom "BoxedRep" (prom "Unlifted")))
  (define int-rr (prom "IntRep"))
  (define word-rr (prom "WordRep"))
  (define addr-rr (prom "AddrRep"))
  (define int32-rr (prom "Int32Rep"))
  ;; TupleRep '[]: State# and (# #)
  (define zero-rr (prom "TupleRep" (prom "[]" (types-t "RuntimeRep"))))

  (define type-lifted (prim-t "TYPE" lifted-rr))
  (define type-unlifted (prim-t "TYPE" unlifted-rr))
  (define constraint-lifted (prim-t "CONSTRAINT" lifted-rr))

  (define int-u (prim-t "Int#"))
  (define char-u (prim-t "Char#"))
  (define int-t (types-t "Int"))
  (define char-t (types-t "Char"))
  (define bool-t (types-t "Bool"))
  (define (list-t a) (types-t "List" a))
  (define (tup2-t a b) `(tcon ,(tuple-name "Tuple2") ,a ,b))
  (define unit-t `(tcon ,(tuple-name "Unit")))
  (define state-t (prim-t "State#" (prim-t "RealWorld")))
  ;; MutableByteArray# RealWorld
  (define mba-t (prim-t "MutableByteArray#" (prim-t "RealWorld")))
  ;; (# a, b #), with the reps of a and b
  (define (utup2-t ra rb a b) (types-t "Tuple2#" ra rb a b))
  ;; (# a, b, c #), with the reps of a, b and c
  (define (utup3-t ra rb rc a b c) (types-t "Tuple3#" ra rb rc a b c))
  ;; (# a, b, c, d #), with the reps of a, b, c and d
  (define (utup4-t ra rb rc rd a b c d) (types-t "Tuple4#" ra rb rc rd a b c d))
  ;; The rep of (# a, b #): TupleRep '[ra, rb]
  (define (utup2-rr ra rb)
    (let ([rr (types-t "RuntimeRep")])
      (prom "TupleRep" (prom ":" rr ra (prom ":" rr rb (prom "[]" rr))))))
  ;; MVar# @{lev} RealWorld a
  (define (mvar-t lev a) (prim-t "MVar#" lev (prim-t "RealWorld") a))
  ;; TVar# @{lev} RealWorld a
  (define (tvar-t lev a) (prim-t "TVar#" lev (prim-t "RealWorld") a))
  (define thread-t (prim-t "ThreadId#"))
  ;; Weak# @{lev} a
  (define (weak-t lev a) (prim-t "Weak#" lev a))
  ;; StablePtr# @{lev} a
  (define (sptr-t lev a) (prim-t "StablePtr#" lev a))
  ;; PromptTag# a
  (define (prompt-tag-t a) (prim-t "PromptTag#" a))
  (define addr-t (prim-t "Addr#"))
  (define word64-u (prim-t "Word64#"))
  (define int32-u (prim-t "Int32#"))

  ;;; Binders and exprs

  (define (id occ n ty rep) `(id (l ,occ ,n) ,ty ,rep #f))
  (define (tybndr occ n kind) `(tybndr (l ,occ ,n) ,kind))
  (define (loc occ n) `(var (l ,occ ,n)))
  (define (gvar name) `(var ,name))
  (define (app f . args) `(app ,f ,@args))
  (define (lam bndrs body) `(lam ,bndrs ,body))
  (define (tyarg ty) `(tyarg ,ty))
  (define (int n) `(lit (num int ,n)))
  (define (lit-char c) `(lit (char ,(char->integer c))))
  ;; case e of b { alts }, of type ty
  (define (case-of e b ty alts) `(case ,e ,b ,ty ,alts))
  (define (alt-con name bndrs rhs) `(alt (acon ,name) ,bndrs ,rhs))
  ;; n# -> rhs
  (define (alt-int n rhs) `(alt (alit (num int ,n)) () ,rhs))
  (define (alt-default rhs) `(alt default () ,rhs))
  (define (let-in b rhs body) `(let (nonrec ,b ,rhs) ,body))
  ;; let rec: binds is a list of (bndr rhs)
  (define (letrec-in binds body)
    `(let (rec ,@(map (lambda (b) `(def ,(car b) ,(cadr b))) binds)) ,body))
  ;; A top-level binding of name, lifted.
  (define (top-bind name ty rhs) `(nonrec (id ,name ,ty lifted #f) ,rhs))
  ;; A recursive one: it names itself.
  (define (top-rec name ty rhs) `(rec (def (id ,name ,ty lifted #f) ,rhs)))

  ;; GHC's values
  (define (boxed n) (app (gvar (types-name "I#")) (int n)))
  (define (chr c) (app (gvar (types-name "C#")) (lit-char c)))
  (define true (gvar (types-name "True")))
  (define false (gvar (types-name "False")))
  (define (cons-of ty h t) (app (gvar (types-name ":")) (tyarg ty) h t))
  (define (nil-of ty) (app (gvar (types-name "[]")) (tyarg ty)))
  (define (list-of ty xs) (fold-right (lambda (x acc) (cons-of ty x acc)) (nil-of ty) xs))
  (define (string-of s) (list-of char-t (map chr (string->list s))))
  (define (tup2 ta tb a b) (app (gvar (tuple-name "(,)")) (tyarg ta) (tyarg tb) a b))

  ;;; Decls

  ;; A tycon binder of kind Type.
  (define (tcb occ n) `(tcb (tybndr (l ,occ ,n) ,type-lifted) anon))
  (define (lazy-field ty rep) `(field one ,ty ,rep (srcbang unpnone strnone) lazy #f))
  ;; A con with lazy unlabelled fields, each (type rep): its REPARGs
  ;; are its fields'. name is the con and its worker.
  (define (con name tag res fields)
    (con-full name tag res (map (lambda (f) (lazy-field (car f) (cadr f))) fields)
              (map (lambda (f) `(reparg ,(car f) ,(cadr f) #f)) fields)))
  (define (con-full name tag res fields repargs)
    `(con ,name ,tag () () ,fields ,res ,name ,repargs #f))
  (define (data name tcbs cons) `(data ,name ,tcbs ,type-lifted ,cons))
  ;; data name = c1 | c2 | ..., of the names in occs; at gives a con's
  ;; name from its occ.
  (define (enum-data name at occs)
    (data name '()
          (map (lambda (occ tag) (con (at occ) tag `(tcon ,name) '()))
               occs (iota-from 1 (length occs)))))
  (define (iota-from k n) (map (lambda (i) (+ k i)) (iota n)))
  (define a0 (tv "a" 0))

  ;;; The ghc-internal modules

  ;; The prims of GHC.Internal.Prim the decls and programs name (its
  ;; iface is built in, so these are only extdecls).
  (define prim-decls
    (let ([rr-tcb `(tcb (tybndr (l "a" 0) ,(types-t "RuntimeRep")) anon)]
          [type-tcb `(tcb (tybndr (l "a" 0) ,type-lifted) anon)])
      `((prim ,(prim-name "TYPE") (,rr-tcb) ,type-lifted)
        (prim ,(prim-name "CONSTRAINT") (,rr-tcb) ,type-lifted)
        (prim ,(prim-name "Int#") () ,(prim-t "TYPE" int-rr))
        (prim ,(prim-name "Char#") () ,(prim-t "TYPE" word-rr))
        (prim ,(prim-name "RealWorld") () ,type-lifted)
        (prim ,(prim-name "State#") (,type-tcb) ,(prim-t "TYPE" zero-rr))
        (prim ,(prim-name "MutableByteArray#") (,type-tcb) ,type-unlifted)
        ;; MVar# @{l} s (a :: TYPE (BoxedRep l))
        (prim ,(prim-name "MVar#")
              ((tcb (tybndr (l "l" 0) ,(types-t "Levity")) (named inferred))
               (tcb (tybndr (l "s" 1) ,type-lifted) anon)
               (tcb (tybndr (l "a" 2) ,(prim-t "TYPE" (prom "BoxedRep" (tv "l" 0))))
                    anon))
              ,type-unlifted)
        ;; TVar# @{l} s (a :: TYPE (BoxedRep l))
        (prim ,(prim-name "TVar#")
              ((tcb (tybndr (l "l" 0) ,(types-t "Levity")) (named inferred))
               (tcb (tybndr (l "s" 1) ,type-lifted) anon)
               (tcb (tybndr (l "a" 2) ,(prim-t "TYPE" (prom "BoxedRep" (tv "l" 0))))
                    anon))
              ,type-unlifted)
        (prim ,(prim-name "ThreadId#") () ,type-unlifted)
        ;; PromptTag# (a :: Type)
        (prim ,(prim-name "PromptTag#") (,type-tcb) ,type-unlifted)
        ;; Weak# @{l} (a :: TYPE (BoxedRep l))
        (prim ,(prim-name "Weak#")
              ((tcb (tybndr (l "l" 0) ,(types-t "Levity")) (named inferred))
               (tcb (tybndr (l "a" 1) ,(prim-t "TYPE" (prom "BoxedRep" (tv "l" 0))))
                    anon))
              ,type-unlifted)
        ;; StablePtr# @{l} (a :: TYPE (BoxedRep l)) :: TYPE AddrRep
        (prim ,(prim-name "StablePtr#")
              ((tcb (tybndr (l "l" 0) ,(types-t "Levity")) (named inferred))
               (tcb (tybndr (l "a" 1) ,(prim-t "TYPE" (prom "BoxedRep" (tv "l" 0))))
                    anon))
              ,(prim-t "TYPE" addr-rr)))))

  ;; A data decl of GHC.Internal.Types.
  (define (types-data occ tcbs cons) (data (types-name occ) tcbs cons))
  (define (types-enum occ occs) (enum-data (types-name occ) types-name occs))

  ;; GHC.Internal.Types, small: the boxes and List the printer knows
  ;; by name, Bool, the RuntimeRep kinds, and the unboxed tuple prims.
  (define types-decls
    (let* ([res (lambda (occ) (types-t occ))]
           [rr (types-t "RuntimeRep")]
           [rr-list (list-t rr)])
      (list
       (types-data "Int" '() (list (con (types-name "I#") 1 int-t `((,int-u int)))))
       (types-data "Char" '() (list (con (types-name "C#") 1 char-t `((,char-u word)))))
       (types-enum "Bool" '("False" "True"))
       (types-data "List" (list (tcb "a" 0))
                   (list (con (types-name "[]") 1 (list-t a0) '())
                         (con (types-name ":") 2 (list-t a0)
                              `((,a0 lifted) (,(list-t a0) lifted)))))
       (types-data "RuntimeRep" '()
                   (append
                    (list (con (types-name "VecRep") 1 rr
                               `((,(res "VecCount") lifted) (,(res "VecElem") lifted)))
                          (con (types-name "TupleRep") 2 rr `((,rr-list lifted)))
                          (con (types-name "SumRep") 3 rr `((,rr-list lifted)))
                          (con (types-name "BoxedRep") 4 rr `((,(res "Levity") lifted))))
                    (map (lambda (occ tag) (con (types-name occ) tag rr '()))
                         '("IntRep" "Int8Rep" "Int16Rep" "Int32Rep" "Int64Rep" "WordRep"
                           "Word8Rep" "Word16Rep" "Word32Rep" "Word64Rep" "AddrRep"
                           "FloatRep" "DoubleRep")
                         (iota-from 5 13))))
       (types-enum "Levity" '("Lifted" "Unlifted"))
       (types-enum "VecCount" '("Vec2" "Vec4" "Vec8" "Vec16" "Vec32" "Vec64"))
       (types-enum "VecElem" '("Int8ElemRep" "Int16ElemRep" "Int32ElemRep" "Int64ElemRep"
                               "Word8ElemRep" "Word16ElemRep" "Word32ElemRep" "Word64ElemRep"
                               "FloatElemRep" "DoubleElemRep"))
       `(prim ,(types-name "Unit#") () ,(prim-t "TYPE" zero-rr))
       ;; (# a #): addrToAny#'s result
       `(prim ,(types-name "Solo#")
          ((tcb (tybndr (l "k" 0) ,rr) (named specified))
           (tcb (tybndr (l "a" 1) ,(prim-t "TYPE" (tv "k" 0))) anon))
          ,(prim-t "TYPE" (prom "TupleRep" (prom ":" rr (tv "k" 0) (prom "[]" rr)))))
       `(prim ,(types-name "Tuple2#")
          ((tcb (tybndr (l "k0" 0) ,rr) (named specified))
           (tcb (tybndr (l "k1" 1) ,rr) (named specified))
           (tcb (tybndr (l "a" 2) ,(prim-t "TYPE" (tv "k0" 0))) anon)
           (tcb (tybndr (l "b" 3) ,(prim-t "TYPE" (tv "k1" 1))) anon))
          ,(prim-t "TYPE"
                   (prom "TupleRep"
                         (prom ":" rr (tv "k0" 0) (prom ":" rr (tv "k1" 1) (prom "[]" rr))))))
       `(prim ,(types-name "Tuple3#")
          ((tcb (tybndr (l "k0" 0) ,rr) (named specified))
           (tcb (tybndr (l "k1" 1) ,rr) (named specified))
           (tcb (tybndr (l "k2" 2) ,rr) (named specified))
           (tcb (tybndr (l "a" 3) ,(prim-t "TYPE" (tv "k0" 0))) anon)
           (tcb (tybndr (l "b" 4) ,(prim-t "TYPE" (tv "k1" 1))) anon)
           (tcb (tybndr (l "c" 5) ,(prim-t "TYPE" (tv "k2" 2))) anon))
          ,(prim-t "TYPE"
                   (prom "TupleRep"
                         (prom ":" rr (tv "k0" 0)
                               (prom ":" rr (tv "k1" 1)
                                     (prom ":" rr (tv "k2" 2) (prom "[]" rr)))))))
       `(prim ,(types-name "Tuple4#")
          ((tcb (tybndr (l "k0" 0) ,rr) (named specified))
           (tcb (tybndr (l "k1" 1) ,rr) (named specified))
           (tcb (tybndr (l "k2" 2) ,rr) (named specified))
           (tcb (tybndr (l "k3" 3) ,rr) (named specified))
           (tcb (tybndr (l "a" 4) ,(prim-t "TYPE" (tv "k0" 0))) anon)
           (tcb (tybndr (l "b" 5) ,(prim-t "TYPE" (tv "k1" 1))) anon)
           (tcb (tybndr (l "c" 6) ,(prim-t "TYPE" (tv "k2" 2))) anon)
           (tcb (tybndr (l "d" 7) ,(prim-t "TYPE" (tv "k3" 3))) anon))
          ,(prim-t "TYPE"
                   (prom "TupleRep"
                         (prom ":" rr (tv "k0" 0)
                               (prom ":" rr (tv "k1" 1)
                                     (prom ":" rr (tv "k2" 2)
                                           (prom ":" rr (tv "k3" 3) (prom "[]" rr)))))))))))

  ;; GHC.Internal.Tuple, small: () and (,).
  (define tuple-decls
    (list (data (tuple-name "Unit") '() (list (con (tuple-name "()") 1 unit-t '())))
          (data (tuple-name "Tuple2") (list (tcb "a" 0) (tcb "b" 1))
                (list (con (tuple-name "(,)") 1 (tup2-t a0 (tv "b" 1))
                           `((,a0 lifted) (,(tv "b" 1) lifted)))))))

  ;;; Static pointers

  (define (sp-name occ) `(e "ghc-internal" "GHC.Internal.StaticPtr" ,occ))
  ;; StaticPtr a
  (define (sp-t a) `(tcon ,(sp-name "StaticPtr") ,a))
  (define info-t `(tcon ,(sp-name "StaticPtrInfo")))
  ;; (Int, Int): makeStatic's loc
  (define loc-t (tup2-t int-t int-t))

  ;; More prims, for the static program and its ghc-internal modules
  ;; only: Addr#, Word64# and Int32#. Not in prim-decls, so the other
  ;; fixtures stay as they are.
  (define static-prim-decls
    `((prim ,(prim-name "Addr#") () ,(prim-t "TYPE" addr-rr))
      (prim ,(prim-name "Word64#") () ,(prim-t "TYPE" (prom "Word64Rep")))
      (prim ,(prim-name "Int32#") () ,(prim-t "TYPE" (prom "Int32Rep")))))

  ;; GHC.Internal.StaticPtr, small: the two data decls, as the
  ;; plugin's externals give them.
  (define staticptr-decls
    (list
     (data (sp-name "StaticPtr") (list (tcb "a" 0))
           (list (con (sp-name "StaticPtr") 1 (sp-t a0)
                      `((,word64-u word64) (,word64-u word64) (,info-t lifted)
                        (,a0 lifted)))))
     (data (sp-name "StaticPtrInfo") '()
           (list (con (sp-name "StaticPtrInfo") 1 info-t
                      `((,(list-t char-t) lifted) (,(list-t char-t) lifted)
                        (,loc-t lifted)))))))

  ;;; Main programs
  ;;; tests/run/core/main: Mains that run through runMainIO, and the
  ;;; small ghc-internal modules they need (Exception.Type,
  ;;; Control.Exception.Base, IO.Exception, TopHandler). IO a is
  ;;; written out: State# RealWorld -> (# State# RealWorld, a #), no
  ;;; newtype.

  (define (exc-name occ) `(e "ghc-internal" "GHC.Internal.Exception.Type" ,occ))
  (define (th-name occ) `(e "ghc-internal" "GHC.Internal.TopHandler" ,occ))
  (define exc-t `(tcon ,(exc-name "SomeException")))
  (define dict-t `(tcon ,(exc-name "ExcDict")))
  (define buf-t `(tcon ,(th-name "Buf")))
  (define lifted-lev (prom "Lifted"))

  ;; A closed stand-in for GHC's SomeException, with ExitCode folded in:
  ;; data SomeException = ErrorMsg Addr# | ExitOk | ExitFail Int#
  ;; data ExcDict = ExcDict (SomeException -> [Char])
  (define exception-decls
    (list (data (exc-name "SomeException") '()
                (list (con (exc-name "ErrorMsg") 1 exc-t `((,addr-t addr)))
                      (con (exc-name "ExitOk") 2 exc-t '())
                      (con (exc-name "ExitFail") 3 exc-t `((,int-u int)))))
          (data (exc-name "ExcDict") '()
                (list (con (exc-name "ExcDict") 1 dict-t
                           `((,(arr exc-t (list-t char-t)) lifted)))))))

  ;; data Buf = Buf (MutableByteArray# RealWorld): stdout's buffer.
  (define tophandler-decls
    (list (data (th-name "Buf") '()
                (list (con (th-name "Buf") 1 buf-t `((,mba-t unlifted)))))))

  ;; Serials: each top numbers its local binders from 0 in text order.
  ;; The builders call fresh! in that order (let*), and io-top! and
  ;; io-top-rec! reset the counter. A mutable global is fine here: a
  ;; source runs once, top to bottom.
  (define counter 0)
  (define (fresh!) (let ([k counter]) (set! counter (+ k 1)) k))
  ;; A top of name and type ty, its rhs from (build).
  (define (io-top! name ty build) (set! counter 0) (top-bind name ty (build)))
  (define (io-top-rec! name ty build) (set! counter 0) (top-rec name ty (build)))

  ;; (# State# RealWorld, a #), a lifted
  (define (io-res-of a) (utup2-t zero-rr lifted-rr state-t a))
  ;; IO a
  (define (io-of a) (arr state-t (io-res-of a)))
  ;; (# State# RealWorld, () #)
  (define io-unit (io-res-of unit-t))
  ;; occ args..., occ a GHC.Internal.Prim name
  (define (prim occ . args) (apply app (gvar (prim-name occ)) args))
  ;; (# State# RealWorld #): a void C call's result
  (define solo-st-t (types-t "Solo#" zero-rr state-t))

  ;; Builders. ty is the type of the case they build; k builds the body.

  ;; case (scrut) of t { (# s1, x #) -> k s1 x }. x has type xty, rep
  ;; `rep`, RuntimeRep `rr`.
  (define (bind-io scrut xty rep rr ty k)
    (let* ([e (scrut)] [t (fresh!)] [s1 (fresh!)] [x (fresh!)])
      (case-of e (id "t" t (utup2-t zero-rr rr state-t xty) `(tuple zero ,rep)) ty
        (list (alt-con (types-name "(#,#)")
                       (list (id "s1" s1 state-t 'zero) (id "x" x xty rep))
                (k (loc "s1" s1) (loc "x" x)))))))

  ;; The same for an IO () result: k gets s1.
  (define (then-io scrut ty k)
    (bind-io scrut unit-t 'lifted lifted-rr ty (lambda (s x) (k s))))

  ;; case (scrut) of s1 { DEFAULT -> k s1 }, scrut a State#
  (define (then-st scrut ty k)
    (let* ([e (scrut)] [s1 (fresh!)])
      (case-of e (id "s1" s1 state-t 'zero) ty (list (alt-default (k (loc "s1" s1)))))))

  ;; case (scrut) of t { (# s1 #) -> k s1 }, scrut a void C call
  (define (then-void scrut ty k)
    (let* ([e (scrut)] [t (fresh!)] [s1 (fresh!)])
      (case-of e (id "t" t solo-st-t '(tuple zero)) ty
        (list (alt-con (types-name "MkSolo#") (list (id "s1" s1 state-t 'zero))
                (k (loc "s1" s1)))))))

  ;; \s -> body s
  (define (io-lam body)
    (let* ([s (fresh!)])
      (lam (list (id "s" s state-t 'zero)) (body (loc "s" s)))))

  ;; (# s, () #)
  (define (ret-unit s)
    (app (gvar (types-name "(#,#)")) (tyarg zero-rr) (tyarg lifted-rr) (tyarg state-t)
         (tyarg unit-t) s (gvar (tuple-name "()"))))

  ;; "text"#, an Addr# literal
  (define (str-lit text) `(lit (string ,(string->utf8 text))))

  ;; A ccall of label, of type ty.
  (define (ccall label ty) `(fcall ccall unsafe (static ,label #t) #f ,ty))

  ;; putBuf "text"# s
  (define (put-buf text s) (app (gvar (th-name "putBuf")) (str-lit text) s))

  ;; raiseIO# @Lifted @LiftedRep @SomeException @a payload s
  (define (raise-io a payload s)
    (app (gvar (prim-name "raiseIO#")) (tyarg lifted-lev) (tyarg lifted-rr) (tyarg exc-t)
         (tyarg a) payload s))

  ;; catch# @LiftedRep @Lifted @a @SomeException io h s
  (define (catch-io a io h s)
    (app (gvar (prim-name "catch#")) (tyarg lifted-rr) (tyarg lifted-lev) (tyarg a)
         (tyarg exc-t) io h s))

  ;; ErrorMsg "text"#
  (define (error-msg text) (app (gvar (exc-name "ErrorMsg")) (str-lit text)))
  ;; ExitFail n#
  (define (exit-fail n) (app (gvar (exc-name "ExitFail")) (int n)))

  ;; The lines of a main.vcore: the header, the extids (occs plus
  ;; (#,#), () and MkSolo#, and TopHandler's two), all extdecls, then
  ;; tops.
  (define (main-module occs tops)
    `((vhc-core 2)
      (header "main" "Main" (flags 1 () ())
              ((dep "ghc-internal" "GHC.Internal.TopHandler")) () #t)
      ,@(sorted-extids (append (ghc-extids (append '("(#,#)" "()" "MkSolo#") occs))
                                  th-extids))
      ,@main-extdecls
      ,@tops))

  ;; The lines of a main.vcore with foreign import wrappers: as
  ;; main-module, with Main's own decls first, the IO extdecl, and the
  ;; fwrapper entries last.
  (define (ffi-main-module occs decls tops fwrappers)
    `((vhc-core 2)
      (header "main" "Main" (flags 1 () ())
              ((dep "ghc-internal" "GHC.Internal.TopHandler")) () #t)
      ,@decls
      ,@(sorted-extids (append (ghc-extids (append '("(#,#)" "()" "MkSolo#") occs))
                                  th-extids))
      ,@(sorted-extdecls (cons io-extdecl main-extdecls))
      ,@tops
      ,@fwrappers))

  ;; main :: IO (), its rhs from (build).
  (define (main-top build) (io-top! (main-name "Main" "main") (io-of unit-t) build))

  ;; :Main.main = runMainIO @() main
  (define run-main-top
    (top-bind `(e "main" ":Main" "main") (io-of unit-t)
              (app (gvar (th-name "runMainIO")) (tyarg unit-t)
                   (gvar (main-name "Main" "main")))))

  ;;; FFI wrappers
  ;;; The mini Types has no IO (IO a is written out), but an fwrapper
  ;;; TYPE names it: lowering reads IO t as an io signature. So the
  ;;; main/ffi-* programs get IO as an abstract extdecl.

  ;; IO a, as GHC.Internal.Types.IO
  (define (io-tc-t a) (types-t "IO" a))
  (define io-extdecl `(extdecl (abstract ,(types-name "IO") (,(tcb "a" 0)) ,type-lifted)))

  ;; A dynamic ccall of safety (a symbol), of type ty: its first arg is
  ;; the C function's address.
  (define (dyn-ccall safety ty) `(fcall ccall ,safety dynamic #f ,ty))
  ;; A safe ccall of label, of type ty.
  (define (safe-ccall label ty) `(fcall ccall safe (static ,label #t) #f ,ty))

  ;; A foreign import wrapper's binding, as GHC's: makeStablePtr# f,
  ;; then createAdjustor sp &label "ts"#. f has type fty, label is the
  ;; module's fwrapper label and ts GHC's typestring. k gets the state
  ;; and the FunPtr's Addr#; ty is the type of the case.
  (define (new-wrapper fty f label ts s ty k)
    (bind-io (lambda () (prim "makeStablePtr#" (tyarg lifted-lev) (tyarg fty) f s))
             (sptr-t lifted-lev fty) 'addr addr-rr ty
      (lambda (s1 sp)
        (bind-io (lambda ()
                   (app `(fcall ccall unsafe (static "createAdjustor" #t) #f
                           ,(arrs (sptr-t lifted-lev fty) addr-t addr-t state-t
                                  (utup2-t zero-rr addr-rr state-t addr-t)))
                        sp `(lit (label ,label isfunction)) (str-lit ts) s1))
                 addr-t 'addr addr-rr ty k))))

  ;;; Extids and extdecls

  (define (vanilla-extid name ty) `(extid ,name ,ty lifted vanilla))
  (define (worker-extid name ty) `(extid ,name ,ty lifted worker))

  ;; The worker extid of con, of the data decl decl: forall the tycon
  ;; binders, an arrow per REPARG, to the tycon applied to them (the
  ;; type lint wants, §6.1).
  (define (con-worker-extid decl c)
    (let* ([tcbs (caddr decl)]
           [bndrs (map cadr tcbs)]
           [res `(tcon ,(cadr decl) ,@(map (lambda (b) `(tv ,(cadr b))) bndrs))]
           [body (fold-right (lambda (r acc) (arr (cadr r) acc)) res (list-ref c 8))])
      (worker-extid (cadr c)
                    (fold-right (lambda (b acc) `(forall ,b specified ,acc)) body bndrs))))

  ;; The worker extids of the cons of the data decls in decls.
  (define (worker-extids decls)
    (apply append
           (map (lambda (d)
                  (if (eq? (car d) 'data)
                      (map (lambda (c) (con-worker-extid d c)) (list-ref d 4))
                      '()))
                decls)))

  (define int-op (arrs int-u int-u int-u))
  ;; forall d. ...
  (define (forall-d f) (forall "d" 0 type-lifted (f (tv "d" 0))))
  (define (primop occ ty) `(extid ,(prim-name occ) ,ty lifted primop))
  ;; forall {occ_n :: kind}. body
  (define (forall-inf occ n kind body) `(forall ,(tybndr occ n kind) inferred ,body))
  ;; TYPE (BoxedRep lev)
  (define (boxed-kind lev) (prim-t "TYPE" (prom "BoxedRep" lev)))
  ;; State# RealWorld -> (# State# RealWorld, a #), a :: TYPE r
  (define (io-t r a) (arrs state-t (utup2-t zero-rr r state-t a)))
  ;; raise#'s and raiseIO#'s type: forall {l} {r} (a :: TYPE (BoxedRep
  ;; l)) (b :: TYPE r). a -> (res r b)
  (define (raise-t res)
    (let ([r (tv "r" 1)] [b (tv "b" 3)])
      (forall-inf "l" 0 (types-t "Levity")
        (forall-inf "r" 1 (types-t "RuntimeRep")
          (forall "a" 2 (boxed-kind (tv "l" 0))
            (forall "b" 3 (prim-t "TYPE" r)
              (arr (tv "a" 2) (res r b))))))))

  ;; The mask primops' type: forall {r} (a :: TYPE r). (io-t r a) ->
  ;; (io-t r a)
  (define mask-t
    (let ([a (tv "a" 1)])
      (forall-inf "r" 0 (types-t "RuntimeRep")
        (forall "a" 1 (prim-t "TYPE" (tv "r" 0))
          (arr (io-t (tv "r" 0) a) (io-t (tv "r" 0) a))))))

  ;; The type of fork# and forkOn#: forall {r} (a :: TYPE r). f gets
  ;; the action's type (io-t r a) and the result's.
  (define (fork-t f)
    (forall-inf "r" 0 (types-t "RuntimeRep")
      (forall "a" 1 (prim-t "TYPE" (tv "r" 0))
        (f (io-t (tv "r" 0) (tv "a" 1))
           (utup2-t zero-rr unlifted-rr state-t thread-t)))))

  ;; The MVar primops' type: forall {l} d (a :: TYPE (BoxedRep l)),
  ;; GHC's binder order. f gets the MVar# type, a and State# d, and
  ;; builds the arrow.
  (define (mvar-op-t f)
    (let ([d (tv "d" 1)] [a (tv "a" 2)])
      (forall-inf "l" 0 (types-t "Levity")
        (forall "d" 1 type-lifted
          (forall "a" 2 (boxed-kind (tv "l" 0))
            (f (prim-t "MVar#" (tv "l" 0) d a) a (prim-t "State#" d)))))))
  ;; The rep of a in mvar-op-t and tvar-op-t: BoxedRep l.
  (define boxed-a-rr (prom "BoxedRep" (tv "l" 0)))

  ;; The type of readTVar#, readTVarIO# and writeTVar#: forall {l} d
  ;; (a :: TYPE (BoxedRep l)), as mvar-op-t. f gets the TVar# type, a
  ;; and State# d.
  (define (tvar-op-t f)
    (let ([d (tv "d" 1)] [a (tv "a" 2)])
      (forall-inf "l" 0 (types-t "Levity")
        (forall "d" 1 type-lifted
          (forall "a" 2 (boxed-kind (tv "l" 0))
            (f (prim-t "TVar#" (tv "l" 0) d a) a (prim-t "State#" d)))))))

  ;; forall {l} (a :: TYPE (BoxedRep l)). (f a)
  (define (lev-op-t f)
    (forall-inf "l" 0 (types-t "Levity")
      (forall "a" 1 (boxed-kind (tv "l" 0)) (f (tv "a" 1)))))

  ;; The STM primops' type: forall {l} (a :: TYPE (BoxedRep l)). f gets
  ;; the STM action type of a.
  (define (stm-op-t f)
    (let ([a (tv "a" 1)])
      (forall-inf "l" 0 (types-t "Levity")
        (forall "a" 1 (boxed-kind (tv "l" 0))
          (f (io-t (prom "BoxedRep" (tv "l" 0)) a))))))

  ;; The extids of GHC's names a program may use: the primops, the
  ;; unboxed tuple workers, and the workers of the ghc-internal decls.
  (define ghc-extid-table
    (map (lambda (x) (cons (cadddr (cadr x)) x))
         (append
          (list
           (primop "+#" int-op)
           (primop "-#" int-op)
           (primop "*#" int-op)
           (primop "quotInt#" int-op)
           (primop "quotRemInt#" (arrs int-u int-u (utup2-t int-rr int-rr int-u int-u)))
           (primop "raiseDivZero#"
                   `(forall (tybndr (l "r" 0) ,(types-t "RuntimeRep")) inferred
                      (forall (tybndr (l "b" 1) ,(prim-t "TYPE" (tv "r" 0))) specified
                        ,(arr (types-t "Unit#") (tv "b" 1)))))
           ;; GHC's binder order: inferred reps and levities first, by
           ;; first use (genprimopcode's ppTyVarBinders).
           (primop "catch#"
                   (let ([r (tv "r" 0)] [a (tv "a" 2)])
                     (forall-inf "r" 0 (types-t "RuntimeRep")
                       (forall-inf "l" 1 (types-t "Levity")
                         (forall "a" 2 (prim-t "TYPE" r)
                           (forall "b" 3 (boxed-kind (tv "l" 1))
                             (arrs (io-t r a)
                                   (arr (tv "b" 3) (io-t r a))
                                   (io-t r a))))))))
           (primop "maskAsyncExceptions#" mask-t)
           (primop "maskUninterruptible#" mask-t)
           (primop "unmaskAsyncExceptions#" mask-t)
           (primop "getMaskingState#"
                   (arr state-t (utup2-t zero-rr int-rr state-t int-u)))
           (primop "raise#" (raise-t (lambda (r b) b)))
           (primop "raiseIO#" (raise-t (lambda (r b) (io-t r b))))
           `(extid ,(prim-name "seq")
              (forall (tybndr (l "r" 0) ,(types-t "RuntimeRep")) inferred
                ,(forall "a" 1 type-lifted
                   (forall "b" 2 (prim-t "TYPE" (tv "r" 0))
                     (arrs (tv "a" 1) (tv "b" 2) (tv "b" 2)))))
              lifted vanilla)
           `(extid ,(prim-name "realWorld#") ,state-t zero vanilla)
           (primop "newByteArray#"
                   (forall-d (lambda (d)
                               (arrs int-u (prim-t "State#" d)
                                     (utup2-t zero-rr unlifted-rr (prim-t "State#" d)
                                              (prim-t "MutableByteArray#" d))))))
           (primop "readIntArray#"
                   (forall-d (lambda (d)
                               (arrs (prim-t "MutableByteArray#" d) int-u (prim-t "State#" d)
                                     (utup2-t zero-rr int-rr (prim-t "State#" d) int-u)))))
           (primop "writeIntArray#"
                   (forall-d (lambda (d)
                               (arrs (prim-t "MutableByteArray#" d) int-u int-u
                                     (prim-t "State#" d) (prim-t "State#" d)))))
           (primop ">=#" int-op)
           (primop "plusAddr#" (arrs addr-t int-u addr-t))
           (primop "indexAddrOffAddr#" (arrs addr-t int-u addr-t))
           (primop "writeCharArray#"
                   (forall-d (lambda (d)
                               (arrs (prim-t "MutableByteArray#" d) int-u char-u
                                     (prim-t "State#" d) (prim-t "State#" d)))))
           (primop "indexCharOffAddr#" (arrs addr-t int-u char-u))
           (primop "indexWord64OffAddr#" (arrs addr-t int-u word64-u))
           (primop "eqWord64#" (arrs word64-u word64-u int-u))
           (primop "eqAddr#" (arrs addr-t addr-t int-u))
           (primop "intToInt32#" (arr int-u int32-u))
           (primop "int32ToInt#" (arr int32-u int-u))
           `(extid ,(prim-name "nullAddr#") ,addr-t addr vanilla)
           (primop "newPinnedByteArray#"
                   (forall-d (lambda (d)
                               (arrs int-u (prim-t "State#" d)
                                     (utup2-t zero-rr unlifted-rr (prim-t "State#" d)
                                              (prim-t "MutableByteArray#" d))))))
           (primop "writeWord64Array#"
                   (forall-d (lambda (d)
                               (arrs (prim-t "MutableByteArray#" d) int-u word64-u
                                     (prim-t "State#" d) (prim-t "State#" d)))))
           (primop "readAddrArray#"
                   (forall-d (lambda (d)
                               (arrs (prim-t "MutableByteArray#" d) int-u (prim-t "State#" d)
                                     (utup2-t zero-rr addr-rr (prim-t "State#" d) addr-t)))))
           (primop "mutableByteArrayContents#"
                   (forall-d (lambda (d) (arr (prim-t "MutableByteArray#" d) addr-t))))
           ;; forall {l} (a :: TYPE (BoxedRep l)). Addr# -> (# a #)
           (primop "addrToAny#"
                   (lev-op-t (lambda (a)
                               (arr addr-t (types-t "Solo#" boxed-a-rr a)))))
           ;; forall {l} (a :: TYPE (BoxedRep l)) d. a -> State# d -> State# d
           (primop "touch#"
                   (forall-inf "l" 0 (types-t "Levity")
                     (forall "a" 1 (boxed-kind (tv "l" 0))
                       (forall "d" 2 type-lifted
                         (arrs (tv "a" 1) (prim-t "State#" (tv "d" 2))
                               (prim-t "State#" (tv "d" 2)))))))
           (primop "newMVar#"
                   (mvar-op-t (lambda (mv a sd)
                                (arr sd (utup2-t zero-rr unlifted-rr sd mv)))))
           (primop "takeMVar#"
                   (mvar-op-t (lambda (mv a sd)
                                (arrs mv sd (utup2-t zero-rr boxed-a-rr sd a)))))
           (primop "readMVar#"
                   (mvar-op-t (lambda (mv a sd)
                                (arrs mv sd (utup2-t zero-rr boxed-a-rr sd a)))))
           (primop "putMVar#" (mvar-op-t (lambda (mv a sd) (arrs mv a sd sd))))
           (primop "tryTakeMVar#"
                   (mvar-op-t (lambda (mv a sd)
                                (arrs mv sd
                                      (utup3-t zero-rr int-rr boxed-a-rr sd int-u a)))))
           (primop "tryReadMVar#"
                   (mvar-op-t (lambda (mv a sd)
                                (arrs mv sd
                                      (utup3-t zero-rr int-rr boxed-a-rr sd int-u a)))))
           (primop "tryPutMVar#"
                   (mvar-op-t (lambda (mv a sd)
                                (arrs mv a sd (utup2-t zero-rr int-rr sd int-u)))))
           (primop "isEmptyMVar#"
                   (mvar-op-t (lambda (mv a sd)
                                (arrs mv sd (utup2-t zero-rr int-rr sd int-u)))))
           (primop "atomically#" (stm-op-t (lambda (io) (arr io io))))
           (primop "retry#" (stm-op-t (lambda (io) io)))
           (primop "catchRetry#" (stm-op-t (lambda (io) (arrs io io io))))
           ;; forall {l} (a :: TYPE (BoxedRep l)) b.
           (primop "catchSTM#"
                   (let ([a (tv "a" 1)] [b (tv "b" 2)])
                     (forall-inf "l" 0 (types-t "Levity")
                       (forall "a" 1 (boxed-kind (tv "l" 0))
                         (forall "b" 2 type-lifted
                           (let ([io (io-t (prom "BoxedRep" (tv "l" 0)) a)])
                             (arrs io (arr b io) io)))))))
           ;; forall {l} (a :: TYPE (BoxedRep l)) d: a before d.
           (primop "newTVar#"
                   (let ([a (tv "a" 1)] [d (tv "d" 2)])
                     (forall-inf "l" 0 (types-t "Levity")
                       (forall "a" 1 (boxed-kind (tv "l" 0))
                         (forall "d" 2 type-lifted
                           (arrs a (prim-t "State#" d)
                                 (utup2-t zero-rr unlifted-rr (prim-t "State#" d)
                                          (prim-t "TVar#" (tv "l" 0) d a))))))))
           (primop "readTVar#"
                   (tvar-op-t (lambda (tvr a sd)
                                (arrs tvr sd (utup2-t zero-rr boxed-a-rr sd a)))))
           (primop "readTVarIO#"
                   (tvar-op-t (lambda (tvr a sd)
                                (arrs tvr sd (utup2-t zero-rr boxed-a-rr sd a)))))
           (primop "writeTVar#" (tvar-op-t (lambda (tvr a sd) (arrs tvr a sd sd))))
           ;; forall {r} (a :: TYPE r). (io-t r a) -> State# RealWorld
           ;;   -> (# State# RealWorld, ThreadId# #)
           (primop "fork#" (fork-t (lambda (io res) (arrs io state-t res))))
           (primop "forkOn#" (fork-t (lambda (io res) (arrs int-u io state-t res))))
           (primop "yield#" (arr state-t state-t))
           (primop "delay#"
                   (forall-d (lambda (d)
                               (arrs int-u (prim-t "State#" d) (prim-t "State#" d)))))
           ;; forall a. ThreadId# -> a -> State# RealWorld -> State# RealWorld
           (primop "killThread#"
                   (forall "a" 0 type-lifted (arrs thread-t (tv "a" 0) state-t state-t)))
           (primop "readIntOffAddr#"
                   (forall-d (lambda (d)
                               (arrs addr-t int-u (prim-t "State#" d)
                                     (utup2-t zero-rr int-rr (prim-t "State#" d)
                                              int-u)))))
           (primop "chr#" (arr int-u char-u))
           (primop "ord#" (arr char-u int-u))
           (primop "waitRead#"
                   (forall-d (lambda (d)
                               (arrs int-u (prim-t "State#" d) (prim-t "State#" d)))))
           (primop "readInt32Array#"
                   (forall-d (lambda (d)
                               (arrs (prim-t "MutableByteArray#" d) int-u (prim-t "State#" d)
                                     (utup2-t zero-rr int32-rr (prim-t "State#" d) int32-u)))))
           (primop "myThreadId#" (arr state-t (utup2-t zero-rr unlifted-rr state-t thread-t)))
           (primop "threadStatus#"
                   (arrs thread-t state-t
                         (utup4-t zero-rr int-rr int-rr int-rr state-t int-u int-u int-u)))
           ;; forall {l} {k} (a :: TYPE (BoxedRep l)) (b :: TYPE (BoxedRep k)) c.
           (primop "mkWeak#"
                   (let ([a (tv "a" 2)] [b (tv "b" 3)] [c (tv "c" 4)])
                     (forall-inf "l" 0 (types-t "Levity")
                       (forall-inf "k" 1 (types-t "Levity")
                         (forall "a" 2 (boxed-kind (tv "l" 0))
                           (forall "b" 3 (boxed-kind (tv "k" 1))
                             (forall "c" 4 type-lifted
                               (arrs a b (io-t lifted-rr c) state-t
                                     (utup2-t zero-rr unlifted-rr state-t
                                              (weak-t (tv "k" 1) b))))))))))
           ;; forall {l} (a :: TYPE (BoxedRep l)).
           (primop "deRefWeak#"
                   (lev-op-t (lambda (a)
                               (arrs (weak-t (tv "l" 0) a) state-t
                                     (utup3-t zero-rr int-rr boxed-a-rr state-t int-u a)))))
           ;; forall {l} (a :: TYPE (BoxedRep l)) b.
           (primop "finalizeWeak#"
                   (let ([a (tv "a" 1)] [b (tv "b" 2)])
                     (forall-inf "l" 0 (types-t "Levity")
                       (forall "a" 1 (boxed-kind (tv "l" 0))
                         (forall "b" 2 type-lifted
                           (arrs (weak-t (tv "l" 0) a) state-t
                                 (utup3-t zero-rr int-rr lifted-rr state-t int-u
                                          (io-t lifted-rr b))))))))
           ;; forall {l} (a :: TYPE (BoxedRep l)). Addr# -> Addr# -> Int# -> Addr#
           ;;   -> Weak# a -> State# RealWorld -> (# State# RealWorld, Int# #)
           (primop "addCFinalizerToWeak#"
                   (lev-op-t (lambda (a)
                               (arrs addr-t addr-t int-u addr-t (weak-t (tv "l" 0) a)
                                     state-t (utup2-t zero-rr int-rr state-t int-u)))))
           ;; forall {l} (a :: TYPE (BoxedRep l)). Array# a -> Int# -> (# a #)
           (primop "indexArray#"
                   (lev-op-t (lambda (a)
                               (arrs (prim-t "Array#" (tv "l" 0) a) int-u
                                     (types-t "Solo#" boxed-a-rr a)))))
           (primop "makeStablePtr#"
                   (lev-op-t (lambda (a)
                               (arrs a state-t
                                     (utup2-t zero-rr addr-rr state-t
                                              (sptr-t (tv "l" 0) a))))))
           (primop "deRefStablePtr#"
                   (lev-op-t (lambda (a)
                               (arrs (sptr-t (tv "l" 0) a) state-t
                                     (utup2-t zero-rr boxed-a-rr state-t a)))))
           ;; forall {l} {r} (a :: TYPE (BoxedRep l)) d (b :: TYPE r).
           (primop "keepAlive#"
                   (let ([a (tv "a" 2)] [d (tv "d" 3)] [b (tv "b" 4)])
                     (forall-inf "l" 0 (types-t "Levity")
                       (forall-inf "r" 1 (types-t "RuntimeRep")
                         (forall "a" 2 (boxed-kind (tv "l" 0))
                           (forall "d" 3 type-lifted
                             (forall "b" 4 (prim-t "TYPE" (tv "r" 1))
                               (arrs a (prim-t "State#" d)
                                     (arr (prim-t "State#" d) b)
                                     b))))))))
           ;; forall a. State# RealWorld -> (# State# RealWorld, PromptTag# a #)
           (primop "newPromptTag#"
                   (forall "a" 0 type-lifted
                     (arr state-t (utup2-t zero-rr unlifted-rr state-t
                                           (prompt-tag-t (tv "a" 0))))))
           ;; forall a. PromptTag# a -> IO# a -> IO# a, with
           ;; IO# a = State# RealWorld -> (# State# RealWorld, a #)
           (primop "prompt#"
                   (let ([a (tv "a" 0)])
                     (forall "a" 0 type-lifted
                       (arrs (prompt-tag-t a) (io-t lifted-rr a) (io-t lifted-rr a)))))
           ;; forall {r} a (b :: TYPE r). PromptTag# a
           ;;   -> ((IO# b -> IO# a) -> IO# a) -> IO# b, IO# as above
           (primop "control0#"
                   (let ([r (tv "r" 0)] [a (tv "a" 1)] [b (tv "b" 2)])
                     (forall-inf "r" 0 (types-t "RuntimeRep")
                       (forall "a" 1 type-lifted
                         (forall "b" 2 (prim-t "TYPE" r)
                           (arrs (prompt-tag-t a)
                                 (arr (arr (io-t r b) (io-t lifted-rr a))
                                      (io-t lifted-rr a))
                                 (io-t r b)))))))
           `(extid ,(types-name "(##)") ,(types-t "Unit#") zero worker)
           `(extid ,(types-name "MkSolo#")
              (forall (tybndr (l "k" 0) ,(types-t "RuntimeRep")) specified
                (forall (tybndr (l "a" 1) ,(prim-t "TYPE" (tv "k" 0))) specified
                  ,(arr (tv "a" 1) (types-t "Solo#" (tv "k" 0) (tv "a" 1)))))
              lifted worker)
           `(extid ,(types-name "(#,#)")
              (forall (tybndr (l "k0" 0) ,(types-t "RuntimeRep")) inferred
                (forall (tybndr (l "k1" 1) ,(types-t "RuntimeRep")) inferred
                  (forall (tybndr (l "a" 2) ,(prim-t "TYPE" (tv "k0" 0))) specified
                    (forall (tybndr (l "b" 3) ,(prim-t "TYPE" (tv "k1" 1))) specified
                      ,(arrs (tv "a" 2) (tv "b" 3)
                             (types-t "Tuple2#" (tv "k0" 0) (tv "k1" 1) (tv "a" 2)
                                      (tv "b" 3)))))))
              lifted worker)
           `(extid ,(types-name "(#,,#)")
              (forall (tybndr (l "k0" 0) ,(types-t "RuntimeRep")) inferred
                (forall (tybndr (l "k1" 1) ,(types-t "RuntimeRep")) inferred
                  (forall (tybndr (l "k2" 2) ,(types-t "RuntimeRep")) inferred
                    (forall (tybndr (l "a" 3) ,(prim-t "TYPE" (tv "k0" 0))) specified
                      (forall (tybndr (l "b" 4) ,(prim-t "TYPE" (tv "k1" 1))) specified
                        (forall (tybndr (l "c" 5) ,(prim-t "TYPE" (tv "k2" 2))) specified
                          ,(arrs (tv "a" 3) (tv "b" 4) (tv "c" 5)
                                 (types-t "Tuple3#" (tv "k0" 0) (tv "k1" 1) (tv "k2" 2)
                                          (tv "a" 3) (tv "b" 4) (tv "c" 5)))))))))
              lifted worker)
           `(extid ,(types-name "(#,,,#)")
              (forall (tybndr (l "k0" 0) ,(types-t "RuntimeRep")) inferred
                (forall (tybndr (l "k1" 1) ,(types-t "RuntimeRep")) inferred
                  (forall (tybndr (l "k2" 2) ,(types-t "RuntimeRep")) inferred
                    (forall (tybndr (l "k3" 3) ,(types-t "RuntimeRep")) inferred
                      (forall (tybndr (l "a" 4) ,(prim-t "TYPE" (tv "k0" 0))) specified
                        (forall (tybndr (l "b" 5) ,(prim-t "TYPE" (tv "k1" 1))) specified
                          (forall (tybndr (l "c" 6) ,(prim-t "TYPE" (tv "k2" 2))) specified
                            (forall (tybndr (l "d" 7) ,(prim-t "TYPE" (tv "k3" 3))) specified
                              ,(arrs (tv "a" 4) (tv "b" 5) (tv "c" 6) (tv "d" 7)
                                     (types-t "Tuple4#" (tv "k0" 0) (tv "k1" 1) (tv "k2" 2)
                                              (tv "k3" 3) (tv "a" 4) (tv "b" 5) (tv "c" 6)
                                              (tv "d" 7)))))))))))
              lifted worker))
          (worker-extids (append types-decls tuple-decls exception-decls
                                 tophandler-decls)))))

  ;; The extids of GHC's names occs, sorted.
  (define (ghc-extids occs)
    (sorted-extids
     (map (lambda (occ)
            (let ([p (assoc occ ghc-extid-table)])
              (unless p (error 'ghc-extids "no extid for" occ))
              (cdr p)))
          occs)))

  (define (name-key name) (string-append (cadr name) " " (caddr name) " " (cadddr name)))
  (define (sorted-by key xs) (list-sort (lambda (a b) (string<? (key a) (key b))) xs))
  ;; Extids, sorted by (unit, module, occ), §6.1.
  (define (sorted-extids xs) (sorted-by (lambda (x) (name-key (cadr x))) xs))
  ;; Extdecls, sorted the same way.
  (define (sorted-extdecls xs) (sorted-by (lambda (x) (name-key (cadr (cadr x)))) xs))
  ;; The decls ds as extdecls, sorted.
  (define (as-extdecls ds) (sorted-extdecls (map (lambda (d) `(extdecl ,d)) ds)))

  ;; Every decl of GHC.Internal.Prim, Types and Tuple as an extdecl,
  ;; sorted. A program takes them all: an unused one costs nothing.
  (define ghc-extdecls (as-extdecls (append prim-decls types-decls tuple-decls)))

  ;; ghc-extdecls with the static decls too, sorted.
  (define static-extdecls
    (as-extdecls (append prim-decls static-prim-decls types-decls tuple-decls
                         staticptr-decls)))

  ;; Every decl a Main or a mini module may name, as extdecls.
  (define main-extdecls
    (as-extdecls (append prim-decls static-prim-decls types-decls tuple-decls
                         exception-decls tophandler-decls)))

  ;; The two TopHandler names a Main calls.
  (define th-extids
    (list (vanilla-extid (th-name "runMainIO")
                         (let ([io-a (io-of (tv "a" 0))])
                           (forall "a" 0 type-lifted (arr io-a io-a))))
          (vanilla-extid (th-name "putBuf") (arr addr-t (io-of unit-t))))))
