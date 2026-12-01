;;; The source of tests/codegen/shows.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; Values for vhc-run's printer, (vhc backend show): tests/unit/show.ss
;;; compiles it, loads it and prints each top with its TYPE. Own types
;;; for each rule of Note [Show], and GHC's Bool, Int, Char, Double,
;;; Float, Word, List, (,) and () as extdecls (the test never loads
;;; ghc-internal: their cons need no tag table).

(define (prim-name occ) `(e "ghc-internal" "GHC.Internal.Prim" ,occ))
(define (types-name occ) `(e "ghc-internal" "GHC.Internal.Types" ,occ))
(define (tuple-name occ) `(e "ghc-internal" "GHC.Internal.Tuple" ,occ))
(define (prim occ) `(var ,(prim-name occ)))
(define (prim-t occ) `(tcon ,(prim-name occ)))
(define int-t (prim-t "Int#"))
(define (box-t occ) `(tcon ,(types-name occ)))
(define int-box (box-t "Int"))
(define bool-t (box-t "Bool"))
(define char-box (box-t "Char"))
(define (list-t a) `(tcon ,(types-name "List") ,a))
(define (tup-t a b) `(tcon ,(tuple-name "Tuple2") ,a ,b))
(define unit-t `(tcon ,(tuple-name "Unit")))
(define state-t `(tcon ,(prim-name "State#") (tcon ,(prim-name "RealWorld"))))
(define (rep-kind k occ) `(tcon ,(prim-name k) (tprom ,(types-name "BoxedRep")
                                                      (tprom ,(types-name occ)))))
(define type-lifted (rep-kind "TYPE" "Lifted"))
(define constraint-lifted (rep-kind "CONSTRAINT" "Lifted"))
(define (arr a b) `(arrow tt many ,a ,b))
(define (arrs . ts) (if (null? (cdr ts)) (car ts) (arr (car ts) (apply arrs (cdr ts)))))
(define (me occ) `(e "main" "Shows" ,occ))
(define (own occ . args) `(tcon ,(me occ) ,@args))
(define (top occ) `(var ,(me occ)))
(define (loc occ n) `(var (l ,occ ,n)))
(define (id occ n ty rep) `(id (l ,occ ,n) ,ty ,rep #f))
(define (int n) `(lit (num int ,n)))
(define (app f . args) `(app ,f ,@args))
(define (con-app occ . args) `(app (var ,(me occ)) ,@args))
(define (types-app occ . args)
  (if (null? args) `(var ,(types-name occ)) `(app (var ,(types-name occ)) ,@args)))
(define (boxed n) (types-app "I#" (int n)))
(define (chr c) (types-app "C#" `(lit (char ,(char->integer c)))))
(define (top-bind occ ty rhs) `(nonrec (id ,(me occ) ,ty lifted #f) ,rhs))
(define tv-a '(tv (l "a" 0)))
(define tcb-a `(tcb (tybndr (l "a" 0) ,type-lifted) anon))

;; A field: type, rep, implbang (lazy, strict or unpacked), label.
(define (field ty rep bang label)
  `(field one ,ty ,rep
          (srcbang ,(if (eq? bang 'unpacked) 'unpack 'unpnone)
                   ,(if (eq? bang 'lazy) 'strnone 'strstrict))
          ,bang ,label))
(define (lazy ty rep) (field ty rep 'lazy #f))
(define (reparg ty rep) `(reparg ,ty ,rep #f))
;; A con of the module whose repargs are its fields' (no theta, no
;; unpacking): each field (type rep).
(define (con occ tag res fields)
  (con-full occ tag '() '() (map (lambda (f) (lazy (car f) (cadr f))) fields) res
            (map (lambda (f) (reparg (car f) (cadr f))) fields)))
(define (con-full occ tag ex theta fields res repargs)
  `(con ,(me occ) ,tag ,ex ,theta ,fields ,res ,(me occ) ,repargs #f))
(define (data occ tcbs cons) `(data ,(me occ) ,tcbs ,type-lifted ,cons))

;; A cons cell and [] of element type ty.
(define (cons-of ty h t) (types-app ":" `(tyarg ,ty) h t))
(define (nil-of ty) (types-app "[]" `(tyarg ,ty)))
(define (list-of ty xs) (fold-right (lambda (x acc) (cons-of ty x acc)) (nil-of ty) xs))

;; case quotInt# 1# 0# of s { DEFAULT -> I# s }: divide by zero.
;; s is the entry's first binder: serial 0.
(define boom-int
  `(case ,(app (prim "quotInt#") (int 1) (int 0)) ,(id "s" 0 int-t 'int) ,int-box
     ((alt default () ,(types-app "I#" (loc "s" 0))))))

(define opt-int (own "Opt" int-box))

;; Unboxed sums: (# (# #) | Int #), Opt Int unpacked.
(define (rr-prom occ . args) `(tprom ,(types-name occ) ,@args))
(define rr-list `(tcon ,(types-name "RuntimeRep")))
(define unit-rr (rr-prom "TupleRep" (rr-prom "[]" rr-list)))
(define lifted-rr (rr-prom "BoxedRep" (rr-prom "Lifted")))
(define unit-hash `(tcon ,(types-name "Unit#")))
(define sum-t `(tcon ,(types-name "Sum2#") ,unit-rr ,lifted-rr ,unit-hash ,int-box))
;; The alternative worker occ of Sum2# applied to x.
(define (sum-alt occ x)
  (types-app occ `(tyarg ,unit-rr) `(tyarg ,lifted-rr) `(tyarg ,unit-hash) `(tyarg ,int-box) x))
(define (sum-worker occ arg-tv)
  `(extid ,(types-name occ)
     (forall (tybndr (l "k0" 0) ,rr-list) specified
       (forall (tybndr (l "k1" 1) ,rr-list) specified
         (forall (tybndr (l "a" 2) (tcon ,(prim-name "TYPE") (tv (l "k0" 0)))) specified
           (forall (tybndr (l "b" 3) (tcon ,(prim-name "TYPE") (tv (l "k1" 1)))) specified
             (arrow tt one ,arg-tv
               (tcon ,(types-name "Sum2#") (tv (l "k0" 0)) (tv (l "k1" 1)) (tv (l "a" 2))
                     (tv (l "b" 3))))))))
     lifted worker))
(define sum-decls
  `((extdecl
      (prim ,(types-name "Sum2#")
        ((tcb (tybndr (l "k0" 0) ,rr-list) (named specified))
         (tcb (tybndr (l "k1" 1) ,rr-list) (named specified))
         (tcb (tybndr (l "a" 2) (tcon ,(prim-name "TYPE") (tv (l "k0" 0)))) anon)
         (tcb (tybndr (l "b" 3) (tcon ,(prim-name "TYPE") (tv (l "k1" 1)))) anon))
        (tcon ,(prim-name "TYPE")
              ,(rr-prom "SumRep"
                        (rr-prom ":" rr-list '(tv (l "k0" 0))
                                 (rr-prom ":" rr-list '(tv (l "k1" 1)) (rr-prom "[]" rr-list)))))))
    (extdecl (prim ,(types-name "Unit#") () (tcon ,(prim-name "TYPE") ,unit-rr)))))

;; The extdecls and extids, sorted by (unit, module, occ) as §6.1 wants.
(define (name-key d)
  (let ([n (cadr (cadr d))])
    (string-append (cadr n) " " (caddr n) " " (cadddr n))))
(define (sorted ds) (list-sort (lambda (a b) (string<? (name-key a) (name-key b))) ds))
(define (extid-key x)
  (let ([n (cadr x)]) (string-append (cadr n) " " (caddr n) " " (cadddr n))))
(define (sorted-extids xs) (list-sort (lambda (a b) (string<? (extid-key a) (extid-key b))) xs))

;; The worker types of GHC's cons used here.
(define (forall-a ty) `(forall (tybndr (l "a" 0) ,type-lifted) specified ,ty))
(define ghc-extids
  `((extid ,(prim-name "quotInt#") ,(arrs int-t int-t int-t) lifted primop)
    (extid ,(prim-name "realWorld#") ,state-t zero vanilla)
    (extid ,(tuple-name "()") ,unit-t lifted worker)
    (extid ,(tuple-name "(,)")
      (forall (tybndr (l "a" 0) ,type-lifted) specified
        (forall (tybndr (l "b" 1) ,type-lifted) specified
          ,(arrs tv-a '(tv (l "b" 1)) (tup-t tv-a '(tv (l "b" 1))))))
      lifted worker)
    (extid ,(types-name ":") ,(forall-a (arrs tv-a (list-t tv-a) (list-t tv-a))) lifted worker)
    ,(sum-worker "(# _| #)" '(tv (l "a" 2)))
    ,(sum-worker "(# |_ #)" '(tv (l "b" 3)))
    (extid ,(types-name "(##)") ,unit-hash zero worker)
    (extid ,(types-name "C#") ,(arr (prim-t "Char#") char-box) lifted worker)
    (extid ,(types-name "D#") ,(arr (prim-t "Double#") (box-t "Double")) lifted worker)
    (extid ,(types-name "F#") ,(arr (prim-t "Float#") (box-t "Float")) lifted worker)
    (extid ,(types-name "False") ,bool-t lifted worker)
    (extid ,(types-name "I#") ,(arr int-t int-box) lifted worker)
    (extid ,(types-name "True") ,bool-t lifted worker)
    (extid ,(types-name "W#") ,(arr (prim-t "Word#") (box-t "Word")) lifted worker)
    (extid ,(types-name "[]") ,(forall-a (list-t tv-a)) lifted worker)))

;; class C a where { m1 :: a -> Int; m2 :: a }: two methods, so not
;; unary: a dictionary is a record.
(define c-con
  `(con ,(me "C:C") 1 () ()
     ((field many ,(arr tv-a int-box) lifted (srcbang unpnone strnone) lazy #f)
      (field many ,tv-a lifted (srcbang unpnone strnone) lazy #f))
     ,(own "C" tv-a) ,(me "C:C")
     (,(reparg (arr tv-a int-box) 'lifted) ,(reparg tv-a 'lifted)) #f))

;; newtype NAME a? = CON field, and its axiom N:NAME.
(define (newtype occ field-ty label)
  `(newtype ,(me occ) () ,type-lifted
     (con ,(me occ) 1 () () (,(field field-ty 'lifted 'lazy label)) ,(own occ) ,(me occ)
       (,(reparg field-ty 'lifted)) #f)
     ,(me (string-append "N:" occ))))
(define (axiom occ field-ty)
  `(axiom ,(me (string-append "N:" occ)) representational ,(me occ)
     ((branch () () () () ,field-ty ()))))
;; e as a value of the newtype occ over field-ty.
(define (wrap occ field-ty e) `(cast ,e (co representational ,field-ty ,(own occ))))



`((vhc-core 2)
  (header "main" "Shows" (flags 1 () ()) () () #t)
  ;; data Opt a = None | Some a
  ,(data "Opt" (list tcb-a)
         (list (con "None" 1 (own "Opt" tv-a) '())
               (con "Some" 2 (own "Opt" tv-a) `((,tv-a lifted)))))
  ;; data Rec = Rec {ra :: Int, rb :: Bool}
  ,(data "Rec" '()
         (list (con-full "Rec" 1 '() '()
                         (list (field int-box 'lifted 'lazy "ra")
                               (field bool-t 'lifted 'lazy "rb"))
                         (own "Rec")
                         (list (reparg int-box 'lifted) (reparg bool-t 'lifted)))))
  ;; data NE a = a :| [a]
  ,(data "NE" (list tcb-a)
         (list (con ":|" 1 (own "NE" tv-a) `((,tv-a lifted) (,(list-t tv-a) lifted)))))
  ;; data Op = (:+:) Int Int Int: an operator con with three fields
  ,(data "Op" '()
         (list (con ":+:" 1 (own "Op") `((,int-box lifted) (,int-box lifted) (,int-box lifted)))))
  ;; data U = U Int# Word# Char# Double# Float# Int8# Word8# Addr#
  ,(data "U" '()
         (list (con "U" 1 (own "U")
                    `((,int-t int) (,(prim-t "Word#") word) (,(prim-t "Char#") word)
                      (,(prim-t "Double#") double) (,(prim-t "Float#") float)
                      (,(prim-t "Int8#") int8) (,(prim-t "Word8#") word8)
                      (,(prim-t "Addr#") addr)))))
  ;; data N = N Int#: an own box, shown as derived Show does
  ,(data "N" '() (list (con "N" 1 (own "N") `((,int-t int)))))
  ;; data P2 = P2 Int Int
  ,(data "P2" '() (list (con "P2" 1 (own "P2") `((,int-box lifted) (,int-box lifted)))))
  ;; data Pk = Pk {-# UNPACK #-} !Int {-# UNPACK #-} !P2 {-# UNPACK #-} !Age:
  ;; worker Pk :: Int# -> Int -> Int -> Int# -> Pk
  ,(data "Pk" '()
         (list (con-full "Pk" 1 '() '()
                         (list (field int-box 'lifted 'unpacked #f)
                               (field (own "P2") 'lifted 'unpacked #f)
                               (field (own "Age") 'lifted 'unpacked #f))
                         (own "Pk")
                         (list (reparg int-t 'int) (reparg int-box 'lifted)
                               (reparg int-box 'lifted) (reparg int-t 'int)))))
  ;; data US = US {-# UNPACK #-} !(Opt Int) Int: an unpacked sum, a
  ;; word tag then one lifted slot
  ,(data "US" '()
         (list (con-full "US" 1 '() '()
                         (list (field opt-int 'lifted 'unpacked #f) (lazy int-box 'lifted))
                         (own "US")
                         (list `(reparg ,sum-t (sum word lifted) #t)
                               (reparg int-box 'lifted)))))
  ;; data Z = Z (State# RealWorld) Int: a zero-width field
  ,(data "Z" '() (list (con "Z" 1 (own "Z") `((,state-t zero) (,int-box lifted)))))
  ;; data Ex = forall b. Ex b
  ,(data "Ex" '()
         (list (con-full "Ex" 1 `((tybndr (l "b" 0) ,type-lifted)) '()
                         (list (lazy '(tv (l "b" 0)) 'lifted))
                         (own "Ex") (list (reparg '(tv (l "b" 0)) 'lifted)))))
  ;; class C a
  (class ,(me "C") (,tcb-a) ,constraint-lifted 0 ,c-con #f)
  ;; data Th a = C a => Th a: a theta REPARG first
  ,(data "Th" (list tcb-a)
         (list (con-full "Th" 1 '() (list (own "C" tv-a))
                         (list (lazy tv-a 'lifted))
                         (own "Th" tv-a)
                         (list (reparg (own "C" tv-a) 'lifted) (reparg tv-a 'lifted)))))
  ;; data Fn = Fn (Int -> Int): a field of function type
  ,(data "Fn" '() (list (con "Fn" 1 (own "Fn") `((,(arr int-box int-box) lifted)))))
  ;; newtype Age = Age Int; newtype Wrap = Wrap {unWrap :: Int}
  ,(newtype "Age" int-box #f)
  ,(newtype "Wrap" int-box "unWrap")
  ,(axiom "Age" int-box)
  ,(axiom "Wrap" int-box)
  ,@(sorted-extids ghc-extids)
  ,@(sorted (append sum-decls '(
(extdecl
       (data
         (e "ghc-internal" "GHC.Internal.Types" "Bool")
         ()
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
         ((con (e "ghc-internal" "GHC.Internal.Types" "False") 1 () () ()
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
               (e "ghc-internal" "GHC.Internal.Types" "False") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "True") 2 () () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "Bool"))
                (e "ghc-internal" "GHC.Internal.Types" "True") () #f))))
     (extdecl
       (data
         (e "ghc-internal" "GHC.Internal.Types" "Int")
         ()
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
         ((con (e "ghc-internal" "GHC.Internal.Types" "I#") 1 () ()
               ((field one
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#")) int
                  (srcbang unpnone strnone) lazy #f))
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Int"))
               (e "ghc-internal" "GHC.Internal.Types" "I#")
               ((reparg
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "Int#"))
                  int
                  #f))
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
         ((con (e "ghc-internal" "GHC.Internal.Types" "C#") 1 () ()
               ((field one
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "Char#")) word
                  (srcbang unpnone strnone) lazy #f))
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Char"))
               (e "ghc-internal" "GHC.Internal.Types" "C#")
               ((reparg
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "Char#"))
                  word
                  #f))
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
         ((con (e "ghc-internal" "GHC.Internal.Types" "D#") 1 () ()
               ((field one
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
                  double (srcbang unpnone strnone) lazy #f))
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Double"))
               (e "ghc-internal" "GHC.Internal.Types" "D#")
               ((reparg
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "Double#"))
                  double
                  #f))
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
         ((con (e "ghc-internal" "GHC.Internal.Types" "F#") 1 () ()
               ((field one
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "Float#")) float
                  (srcbang unpnone strnone) lazy #f))
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Float"))
               (e "ghc-internal" "GHC.Internal.Types" "F#")
               ((reparg
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "Float#"))
                  float
                  #f))
               #f))))
     (extdecl
       (data
         (e "ghc-internal" "GHC.Internal.Types" "Word")
         ()
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
         ((con (e "ghc-internal" "GHC.Internal.Types" "W#") 1 () ()
               ((field one
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word#")) word
                  (srcbang unpnone strnone) lazy #f))
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Word"))
               (e "ghc-internal" "GHC.Internal.Types" "W#")
               ((reparg
                  (tcon (e "ghc-internal" "GHC.Internal.Prim" "Word#"))
                  word
                  #f))
               #f))))
     (extdecl
       (data
         (e "ghc-internal" "GHC.Internal.Types" "List")
         ((tcb (tybndr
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
         ((con (e "ghc-internal" "GHC.Internal.Types" "[]") 1 () () ()
               (tcon
                 (e "ghc-internal" "GHC.Internal.Types" "List")
                 (tv (l "a" 0)))
               (e "ghc-internal" "GHC.Internal.Types" "[]") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" ":") 2 () ()
                ((field one (tv (l "a" 0)) lifted (srcbang unpnone strnone)
                   lazy #f)
                  (field one
                    (tcon
                      (e "ghc-internal" "GHC.Internal.Types" "List")
                      (tv (l "a" 0)))
                    lifted (srcbang unpnone strnone) lazy #f))
                (tcon
                  (e "ghc-internal" "GHC.Internal.Types" "List")
                  (tv (l "a" 0)))
                (e "ghc-internal" "GHC.Internal.Types" ":")
                ((reparg (tv (l "a" 0)) lifted #f)
                  (reparg
                    (tcon
                      (e "ghc-internal" "GHC.Internal.Types" "List")
                      (tv (l "a" 0)))
                    lifted
                    #f))
                #f))))
     (extdecl
       (data
         (e "ghc-internal" "GHC.Internal.Tuple" "Tuple2")
         ((tcb (tybndr
                 (l "a" 0)
                 (tcon
                   (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
                   (tprom
                     (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                     (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
               anon)
           (tcb (tybndr
                  (l "b" 1)
                  (tcon
                    (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
                    (tprom
                      (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                      (tprom
                        (e "ghc-internal" "GHC.Internal.Types" "Lifted")))))
                anon))
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
         ((con (e "ghc-internal" "GHC.Internal.Tuple" "(,)") 1 () ()
               ((field one (tv (l "a" 0)) lifted (srcbang unpnone strnone)
                  lazy #f)
                 (field one (tv (l "b" 1)) lifted (srcbang unpnone strnone)
                   lazy #f))
               (tcon
                 (e "ghc-internal" "GHC.Internal.Tuple" "Tuple2")
                 (tv (l "a" 0))
                 (tv (l "b" 1)))
               (e "ghc-internal" "GHC.Internal.Tuple" "(,)")
               ((reparg (tv (l "a" 0)) lifted #f)
                 (reparg (tv (l "b" 1)) lifted #f))
               #f))))
     (extdecl
       (data
         (e "ghc-internal" "GHC.Internal.Tuple" "Unit")
         ()
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
         ((con (e "ghc-internal" "GHC.Internal.Tuple" "()") 1 () () ()
               (tcon (e "ghc-internal" "GHC.Internal.Tuple" "Unit"))
               (e "ghc-internal" "GHC.Internal.Tuple" "()") () #f))))
     (extdecl
       (prim
         (e "ghc-internal" "GHC.Internal.Prim" "State#")
         ((tcb (tybndr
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
               (tcon
                 (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))))))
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
         (e "ghc-internal" "GHC.Internal.Prim" "Addr#")
         ()
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom (e "ghc-internal" "GHC.Internal.Types" "AddrRep")))))
     (extdecl
       (prim
         (e "ghc-internal" "GHC.Internal.Prim" "CONSTRAINT")
         ((tcb (tybndr
                 (l "a" 0)
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
               anon))
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))))
     (extdecl
       (prim
         (e "ghc-internal" "GHC.Internal.Prim" "Int8#")
         ()
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom (e "ghc-internal" "GHC.Internal.Types" "Int8Rep")))))
     (extdecl
       (prim
         (e "ghc-internal" "GHC.Internal.Prim" "Word8#")
         ()
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "Word8Rep")))))
     (extdecl
       (data
         (e "ghc-internal" "GHC.Internal.Types" "Levity")
         ()
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
         ((con (e "ghc-internal" "GHC.Internal.Types" "Lifted") 1 () () ()
               (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity"))
               (e "ghc-internal" "GHC.Internal.Types" "Lifted") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Unlifted") 2 () ()
                () (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity"))
                (e "ghc-internal" "GHC.Internal.Types" "Unlifted") () #f))))
     (extdecl
       (data
         (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")
         ()
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
         ((con (e "ghc-internal" "GHC.Internal.Types" "VecRep") 1 () ()
               ((field one
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "VecCount"))
                  lifted (srcbang unpnone strnone) lazy #f)
                 (field one
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
                   lifted (srcbang unpnone strnone) lazy #f))
               (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
               (e "ghc-internal" "GHC.Internal.Types" "VecRep")
               ((reparg
                  (tcon (e "ghc-internal" "GHC.Internal.Types" "VecCount"))
                  lifted
                  #f)
                 (reparg
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
                   lifted
                   #f))
               #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "TupleRep") 2 () ()
                ((field one
                   (tcon
                     (e "ghc-internal" "GHC.Internal.Types" "List")
                     (tcon
                       (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
                   lifted (srcbang unpnone strnone) lazy #f))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (e "ghc-internal" "GHC.Internal.Types" "TupleRep")
                ((reparg
                   (tcon
                     (e "ghc-internal" "GHC.Internal.Types" "List")
                     (tcon
                       (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
                   lifted
                   #f))
                #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "SumRep") 3 () ()
                ((field one
                   (tcon
                     (e "ghc-internal" "GHC.Internal.Types" "List")
                     (tcon
                       (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
                   lifted (srcbang unpnone strnone) lazy #f))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (e "ghc-internal" "GHC.Internal.Types" "SumRep")
                ((reparg
                   (tcon
                     (e "ghc-internal" "GHC.Internal.Types" "List")
                     (tcon
                       (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
                   lifted
                   #f))
                #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "BoxedRep") 4 () ()
                ((field one
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity"))
                   lifted (srcbang unpnone strnone) lazy #f))
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
                ((reparg
                   (tcon (e "ghc-internal" "GHC.Internal.Types" "Levity"))
                   lifted
                   #f))
                #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "IntRep") 5 () () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (e "ghc-internal" "GHC.Internal.Types" "IntRep") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Int8Rep") 6 () () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (e "ghc-internal" "GHC.Internal.Types" "Int8Rep") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Int16Rep") 7 () ()
                ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (e "ghc-internal" "GHC.Internal.Types" "Int16Rep") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Int32Rep") 8 () ()
                ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (e "ghc-internal" "GHC.Internal.Types" "Int32Rep") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Int64Rep") 9 () ()
                ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (e "ghc-internal" "GHC.Internal.Types" "Int64Rep") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "WordRep") 10 () ()
                ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (e "ghc-internal" "GHC.Internal.Types" "WordRep") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Word8Rep") 11 () ()
                ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (e "ghc-internal" "GHC.Internal.Types" "Word8Rep") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Word16Rep") 12 () ()
                ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (e "ghc-internal" "GHC.Internal.Types" "Word16Rep") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Word32Rep") 13 () ()
                ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (e "ghc-internal" "GHC.Internal.Types" "Word32Rep") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Word64Rep") 14 () ()
                ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (e "ghc-internal" "GHC.Internal.Types" "Word64Rep") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "AddrRep") 15 () ()
                ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (e "ghc-internal" "GHC.Internal.Types" "AddrRep") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "FloatRep") 16 () ()
                ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (e "ghc-internal" "GHC.Internal.Types" "FloatRep") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "DoubleRep") 17 () ()
                ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep"))
                (e "ghc-internal" "GHC.Internal.Types" "DoubleRep") ()
                #f))))
     (extdecl
       (prim
         (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
         ((tcb (tybndr
                 (l "a" 0)
                 (tcon (e "ghc-internal" "GHC.Internal.Types" "RuntimeRep")))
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
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "DoubleRep")))))
     (extdecl
       (prim
         (e "ghc-internal" "GHC.Internal.Prim" "Float#")
         ()
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "FloatRep")))))
     (extdecl
       (prim
         (e "ghc-internal" "GHC.Internal.Prim" "Word#")
         ()
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom (e "ghc-internal" "GHC.Internal.Types" "WordRep")))))
     (extdecl
       (data
         (e "ghc-internal" "GHC.Internal.Types" "VecElem")
         ()
         (tcon
           (e "ghc-internal" "GHC.Internal.Prim" "TYPE")
           (tprom
             (e "ghc-internal" "GHC.Internal.Types" "BoxedRep")
             (tprom (e "ghc-internal" "GHC.Internal.Types" "Lifted"))))
         ((con (e "ghc-internal" "GHC.Internal.Types" "Int8ElemRep") 1 ()
               () ()
               (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
               (e "ghc-internal" "GHC.Internal.Types" "Int8ElemRep") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Int16ElemRep") 2 ()
                () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
                (e "ghc-internal" "GHC.Internal.Types" "Int16ElemRep") ()
                #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Int32ElemRep") 3 ()
                () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
                (e "ghc-internal" "GHC.Internal.Types" "Int32ElemRep") ()
                #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Int64ElemRep") 4 ()
                () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
                (e "ghc-internal" "GHC.Internal.Types" "Int64ElemRep") ()
                #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Word8ElemRep") 5 ()
                () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
                (e "ghc-internal" "GHC.Internal.Types" "Word8ElemRep") ()
                #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Word16ElemRep") 6 ()
                () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
                (e "ghc-internal" "GHC.Internal.Types" "Word16ElemRep") ()
                #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Word32ElemRep") 7 ()
                () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
                (e "ghc-internal" "GHC.Internal.Types" "Word32ElemRep") ()
                #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Word64ElemRep") 8 ()
                () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
                (e "ghc-internal" "GHC.Internal.Types" "Word64ElemRep") ()
                #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "FloatElemRep") 9 ()
                () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
                (e "ghc-internal" "GHC.Internal.Types" "FloatElemRep") ()
                #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "DoubleElemRep") 10
                () () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "VecElem"))
                (e "ghc-internal" "GHC.Internal.Types" "DoubleElemRep") ()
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
         ((con (e "ghc-internal" "GHC.Internal.Types" "Vec2") 1 () () ()
               (tcon (e "ghc-internal" "GHC.Internal.Types" "VecCount"))
               (e "ghc-internal" "GHC.Internal.Types" "Vec2") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Vec4") 2 () () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "VecCount"))
                (e "ghc-internal" "GHC.Internal.Types" "Vec4") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Vec8") 3 () () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "VecCount"))
                (e "ghc-internal" "GHC.Internal.Types" "Vec8") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Vec16") 4 () () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "VecCount"))
                (e "ghc-internal" "GHC.Internal.Types" "Vec16") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Vec32") 5 () () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "VecCount"))
                (e "ghc-internal" "GHC.Internal.Types" "Vec32") () #f)
           (con (e "ghc-internal" "GHC.Internal.Types" "Vec64") 6 () () ()
                (tcon (e "ghc-internal" "GHC.Internal.Types" "VecCount"))
                (e "ghc-internal" "GHC.Internal.Types" "Vec64") () #f)))))))
  ;; none = None @Int
  ,(top-bind "none" opt-int (con-app "None" `(tyarg ,int-box)))
  ;; some3 = Some (I# 3#)
  ,(top-bind "some3" opt-int (con-app "Some" `(tyarg ,int-box) (boxed 3)))
  ;; someNeg = Some (I# -3#)
  ,(top-bind "someNeg" opt-int (con-app "Some" `(tyarg ,int-box) (boxed -3)))
  ;; nested = Some (Some (I# 1#))
  ,(top-bind "nested" (own "Opt" opt-int)
             (con-app "Some" `(tyarg ,opt-int) (con-app "Some" `(tyarg ,int-box) (boxed 1))))
  ;; rec = Rec 1 True
  ,(top-bind "rec" (own "Rec") (con-app "Rec" (boxed 1) (types-app "True")))
  ;; someRec = Some rec
  ,(top-bind "someRec" (own "Opt" (own "Rec")) (con-app "Some" `(tyarg ,(own "Rec")) (top "rec")))
  ;; ne = -1 :| [2, 3]
  ,(top-bind "ne" (own "NE" int-box)
             (con-app ":|" `(tyarg ,int-box) (boxed -1) (list-of int-box (list (boxed 2) (boxed 3)))))
  ;; someNe = Some ne
  ,(top-bind "someNe" (own "Opt" (own "NE" int-box))
             (con-app "Some" `(tyarg ,(own "NE" int-box)) (top "ne")))
  ;; op = (:+:) 1 2 3
  ,(top-bind "op" (own "Op") (con-app ":+:" (boxed 1) (boxed 2) (boxed 3)))
  ;; u = U -3# 4## 'c'# -1.5## 0.1# -3#Int8 7#Word8 nullAddr#: fields
  ;; given as literals of their reps
  ,(top-bind "u" (own "U")
             (con-app "U" (int -3) '(lit (num word 4)) '(lit (char 99)) '(lit (num double -3/2))
                      '(lit (num float 1/10)) '(lit (num int8 -3)) '(lit (num word8 7))
                      '(lit nulladdr)))
  ;; n = N -5#
  ,(top-bind "n" (own "N") (con-app "N" (int -5)))
  ;; pk = Pk 1# 2 3 4#: Pk 1 (P2 2 3) (Age 4)
  ,(top-bind "pk" (own "Pk") (con-app "Pk" (int 1) (boxed 2) (boxed 3) (int 4)))
  ;; usSome = US (# | I# 7# #) (I# 8#); usNone = US (# (##) | #) (I# 9#)
  ,(top-bind "usSome" (own "US") (con-app "US" (sum-alt "(# |_ #)" (boxed 7)) (boxed 8)))
  ,(top-bind "usNone" (own "US")
             (con-app "US" (sum-alt "(# _| #)" (types-app "(##)")) (boxed 9)))
  ;; z = Z realWorld# 3
  ,(top-bind "z" (own "Z") (con-app "Z" (prim "realWorld#") (boxed 3)))
  ;; ex = Ex @Int 3
  ,(top-bind "ex" (own "Ex") (con-app "Ex" `(tyarg ,int-box) (boxed 3)))
  ;; dict = C:C (\x -> x) 5: a dictionary
  ,(top-bind "dict" (own "C" int-box)
             (app `(var ,(me "C:C")) `(tyarg ,int-box) `(lam (,(id "x" 0 int-box 'lifted)) ,(loc "x" 0))
                  (boxed 5)))
  ;; th = Th @Int dict 6
  ,(top-bind "th" (own "Th" int-box) (con-app "Th" `(tyarg ,int-box) (top "dict") (boxed 6)))
  ;; fn = Fn (\x -> x); f = \x -> x
  ,(top-bind "f" (arr int-box int-box) `(lam (,(id "x" 0 int-box 'lifted)) ,(loc "x" 0)))
  ,(top-bind "fn" (own "Fn") (con-app "Fn" (top "f")))
  ;; age = Age 7; wrap = Wrap 8
  ,(top-bind "age" (own "Age") (wrap "Age" int-box (boxed 7)))
  ,(top-bind "wrap" (own "Wrap") (wrap "Wrap" int-box (boxed 8)))
  ;; str = "hi\"\n\200\&9\SO\&H"
  ,(top-bind "str" (list-t char-box)
             (list-of char-box (append (map chr (string->list "hi\"\n"))
                                       (list (types-app "C#" '(lit (char 200))) (chr #\9)
                                             (types-app "C#" '(lit (char 14))) (chr #\H)))))
  ;; empty = [] :: [Char]
  ,(top-bind "empty" (list-t char-box) (nil-of char-box))
  ;; ints = [-1, 2]
  ,(top-bind "ints" (list-t int-box) (list-of int-box (list (boxed -1) (boxed 2))))
  ;; tup = (-1, True); unit = ()
  ,(top-bind "tup" (tup-t int-box bool-t)
             (app `(var ,(tuple-name "(,)")) `(tyarg ,int-box) `(tyarg ,bool-t) (boxed -1)
                  (types-app "True")))
  ,(top-bind "unit" unit-t `(var ,(tuple-name "()")))
  ;; nums = (D# -1.5##, (F# 0.1#, W# 5##))
  ,(top-bind "nums" (tup-t (box-t "Double") (tup-t (box-t "Float") (box-t "Word")))
             (app `(var ,(tuple-name "(,)")) `(tyarg ,(box-t "Double"))
                  `(tyarg ,(tup-t (box-t "Float") (box-t "Word")))
                  (types-app "D#" '(lit (num double -3/2)))
                  (app `(var ,(tuple-name "(,)")) `(tyarg ,(box-t "Float")) `(tyarg ,(box-t "Word"))
                       (types-app "F#" '(lit (num float 1/10)))
                       (types-app "W#" '(lit (num word 5))))))
  ;; poly :: forall a. Opt a = None @a
  ,(top-bind "poly" `(forall (tybndr (l "a" 0) ,type-lifted) specified ,(own "Opt" tv-a))
             `(lam ((tybndr (l "a" 1) ,type-lifted)) ,(con-app "None" `(tyarg (tv (l "a" 1))))))
  ;; ones = 1 : ones: a cyclic list
  (rec (def (id ,(me "ones") ,(list-t int-box) lifted #f) ,(cons-of int-box (boxed 1) (top "ones"))))
  ;; boomInt = case quotInt# 1# 0# of s { DEFAULT -> I# s }
  ,(top-bind "boomInt" int-box boom-int)
  ;; lazyBoom = Some boomInt: the field raises when printed
  ,(top-bind "lazyBoom" opt-int (con-app "Some" `(tyarg ,int-box) (top "boomInt")))
  ;; partial = 1 : 2 : boomList
  ,(top-bind "boomList" (list-t int-box) `(case ,boom-int ,(id "b" 1 int-box 'lifted) ,(list-t int-box)
                                             ((alt default () ,(nil-of int-box)))))
  ,(top-bind "partial" (list-t int-box) (cons-of int-box (boxed 1) (cons-of int-box (boxed 2) (top "boomList"))))
  ;; boomStr = 'a' : '\200' : boomChars: the \200 waits for the next char
  ,(top-bind "boomChars" (list-t char-box)
             `(case ,boom-int ,(id "b" 1 int-box 'lifted) ,(list-t char-box)
                ((alt default () ,(nil-of char-box)))))
  ,(top-bind "boomStr" (list-t char-box)
             (cons-of char-box (chr #\a)
                      (cons-of char-box (types-app "C#" '(lit (char 200))) (top "boomChars")))))
