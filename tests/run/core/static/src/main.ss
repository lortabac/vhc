;;; The source of tests/run/core/static/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Main of the static program: two static
;;; forms, and tops that read the static pointer table through the
;;; ccalls base uses (hs_spt_lookup, hs_spt_keys, hs_spt_key_count),
;;; with the store's reps.
;;;
;;; Serials go up in text order in each top: fresh! gives them, and
;;; the builders call it in that order (let*). Scheme evaluates args
;;; in any order, so a builder takes its parts as thunks.
(import (chezscheme) (tests core-src) (only (vhc backend statics) static-key))

(define (me occ) (main-name "Main" occ))
(define (lib occ) (main-name "Lib" occ))
(define n-t `(tcon ,(lib "N")))
(define r-t `(tcon ,(lib "R")))
(define fn-t (arr n-t n-t))
(define rw-t (prim-t "RealWorld"))
(define mba-rw (prim-t "MutableByteArray#" rw-t))
(define unlifted-lev (prom "Unlifted"))
(define lifted-lev (prom "Lifted"))
(define (nn k) (app (gvar (lib "N")) (int k)))
(define (n-of i) (app (gvar (lib "N")) i))
(define (ok x) (app (gvar (lib "Ok")) x))
(define (caught x) (app (gvar (lib "Caught")) x))
(define dflt (gvar (lib "Dflt")))
(define rw (gvar (prim-name "realWorld#")))
(define (prim occ . args) (apply app (gvar (prim-name occ)) args))
(define (w64 k) `(lit (num word64 ,k)))

;; A ccall of label, of type ty.
(define (ccall label ty) `(fcall ccall unsafe (static ,label #t) #f ,ty))
;; The store's types of the three entries.
(define (io-of rr ty) (arr state-t (utup2-t zero-rr rr state-t ty)))
(define lookup-t (arr addr-t (io-of addr-rr addr-t)))
(define keys-t (arrs addr-t int32-u (io-of int32-rr int32-u)))
(define count-t (io-of int32-rr int32-u))

;; makeStatic :: forall a. (Int, Int) -> a -> StaticPtr a
(define make-static `(e "ghc-internal" "GHC.Internal.StaticPtr.Internal" "makeStatic"))
(define make-static-extid
  (vanilla-extid make-static
                 (forall "a" 0 type-lifted (arrs loc-t (tv "a" 0) (sp-t (tv "a" 0))))))

;; makeStatic @ty (line, col) e
(define (static ty line col e)
  (app (gvar make-static) (tyarg ty) (tup2 int-t int-t (boxed line) (boxed col)) e))

;; K1's key, computed as the backend does (D238 (5)).
(define-values (inc-k1 inc-k2) (static-key "main" "Main" 1))

;;; Serials

;; A counter: the builders nest, and the numbers must go up in text
;; order. A mutable global is fine in a fixture source.
(define counter 0)
(define (fresh!) (let ([k counter]) (set! counter (+ k 1)) k))
(define (top occ ty build) (set! counter 0) (top-bind (me occ) ty (build)))

;;; Builders. ty is the type of the case they build; k builds the body.

;; case (scrut) of t { (# s1, x #) -> k s1 x }, x :: xty of rep rr
(define (bind scrut xty rep rr ty k)
  (let* ([e (scrut)]
         [t (fresh!)]
         [s1 (fresh!)]
         [x (fresh!)])
    (case-of e (id "t" t (utup2-t zero-rr rr state-t xty) `(tuple zero ,rep)) ty
      (list (alt-con (types-name "(#,#)")
                     (list (id "s1" s1 state-t 'zero) (id "x" x xty rep))
              (k (loc "s1" s1) (loc "x" x)))))))

;; case (scrut) of s1 { DEFAULT -> k s1 }, scrut a State#
(define (then scrut ty k)
  (let* ([e (scrut)]
         [s1 (fresh!)])
    (case-of e (id "s1" s1 state-t 'zero) ty (list (alt-default (k (loc "s1" s1)))))))

;; case (scrut) of a { DEFAULT -> k a }, scrut an Addr#
(define (let-addr scrut ty k)
  (let* ([e (scrut)]
         [a (fresh!)])
    (case-of e (id "a" a addr-t 'addr) ty (list (alt-default (k (loc "a" a)))))))

;; case (scrut) of p { StaticPtr k1 k2 i v -> k k1 k2 v }, v :: a
(define (open-ptr scrut a ty k)
  (let* ([e (scrut)]
         [p (fresh!)]
         [k1 (fresh!)]
         [k2 (fresh!)]
         [i (fresh!)]
         [v (fresh!)])
    (case-of e (id "p" p (sp-t a) 'lifted) ty
      (list (alt-con (sp-name "StaticPtr")
                     (list (id "k1" k1 word64-u 'word64) (id "k2" k2 word64-u 'word64)
                           (id "i" i info-t 'lifted) (id "v" v a 'lifted))
              (k (loc "k1" k1) (loc "k2" k2) (loc "v" v)))))))

;; case (scrut) of b { DEFAULT -> (no); 0# -> (yes) }, scrut an Int#
(define (if-zero scrut ty yes no)
  (let* ([e (scrut)]
         [b (fresh!)]
         [n (no)]
         [y (yes)])
    (case-of e (id "b" b int-u 'int) ty (list (alt-default n) (alt-int 0 y)))))

;; touch# @Unlifted @(MutableByteArray# RealWorld) @RealWorld mba s
(define (touch mba s)
  (prim "touch#" (tyarg unlifted-lev) (tyarg mba-rw) (tyarg rw-t) mba s))

;; A pinned 16-byte block holding (k1e, k2e), then hs_spt_lookup on
;; its address, the block kept alive across the call (touch#, as
;; base's withArray). k gets the State# and the result r.
(define (lookup s0 k1e k2e ty k)
  (bind (lambda () (prim "newPinnedByteArray#" (tyarg rw-t) (int 16) s0))
        mba-rw 'unlifted unlifted-rr ty
    (lambda (s mba)
      (then (lambda () (prim "writeWord64Array#" (tyarg rw-t) mba (int 0) k1e s)) ty
        (lambda (s)
          (then (lambda () (prim "writeWord64Array#" (tyarg rw-t) mba (int 1) k2e s)) ty
            (lambda (s)
              (let-addr (lambda () (prim "mutableByteArrayContents#" (tyarg rw-t) mba)) ty
                (lambda (a)
                  (bind (lambda () (app (ccall "hs_spt_lookup" lookup-t) a s))
                        addr-t 'addr addr-rr ty
                    (lambda (s r)
                      (then (lambda () (touch mba s)) ty
                        (lambda (s) (k s r))))))))))))))

;; Dflt if r is NULL, else (k v), v the StaticPtr a behind r
;; (addrToAny#, as base's unsafeLookupStaticPtr).
(define (deref r a k)
  (if-zero (lambda () (prim "eqAddr#" r (gvar (prim-name "nullAddr#")))) r-t
    (lambda ()
      (let* ([e (prim "addrToAny#" (tyarg lifted-lev) (tyarg (sp-t a)) r)]
             [solo-t `(tcon ,(types-name "Solo#") ,lifted-rr ,(sp-t a))]
             [t (fresh!)]
             [x (fresh!)])
        (case-of e (id "t" t solo-t '(tuple lifted)) r-t
          (list (alt-con (types-name "MkSolo#") (list (id "x" x (sp-t a) 'lifted))
                  (k (loc "x" x)))))))
    (lambda () dflt)))

;; Ok (N m) when the block at p holds (k1, k2), else Caught (N m).
;; m is an Int32#.
(define (check-key p k1 k2 m)
  (let ([bad (lambda () (caught (n-of (prim "int32ToInt#" m))))])
    (word-is p 0 k1 bad
      (lambda ()
        (word-is p 1 k2 bad
          (lambda () (ok (n-of (prim "int32ToInt#" m)))))))))

;; case eqWord64# (indexWord64OffAddr# p i) k of
;;   { DEFAULT -> (yes); 0# -> (no) }
(define (word-is p i k no yes)
  (if-zero (lambda () (prim "eqWord64#" (prim "indexWord64OffAddr#" p (int i)) k)) r-t
    no yes))

`((vhc-core 2)
  (header "main" "Main" (flags 1 () ()) ((dep "main" "Lib")) () #t)
  ,@(sorted-extids
     (append
      (ghc-extids '("+#" "realWorld#" "(#,#)" "I#" "(,)" "newPinnedByteArray#"
                    "writeWord64Array#" "mutableByteArrayContents#" "readAddrArray#"
                    "touch#" "eqAddr#" "nullAddr#" "addrToAny#" "MkSolo#" "eqWord64#"
                    "indexWord64OffAddr#" "int32ToInt#" "intToInt32#"))
      (list make-static-extid
            (worker-extid (lib "N") (arr int-u n-t))
            (worker-extid (lib "Ok") (arr n-t r-t))
            (worker-extid (lib "Caught") (arr n-t r-t))
            (worker-extid (lib "Dflt") r-t))))
  ,@(sorted-extdecls
     (append
      static-extdecls
      (list
        `(extdecl ,(data (lib "N") '() (list (con (lib "N") 1 n-t `((,int-u int))))))
        `(extdecl ,(data (lib "R") '() (list (con (lib "Ok") 1 r-t `((,n-t lifted)))
                                             (con (lib "Caught") 2 r-t `((,n-t lifted)))
                                             (con (lib "Dflt") 3 r-t '())))))))
  ;; val = N 42#
  ,(top "val" n-t (lambda () (nn 42)))
  ;; ptr = makeStatic @N (1, 2) val (K 0)
  ,(top "ptr" (sp-t n-t) (lambda () (static n-t 1 2 (gvar (me "val")))))
  ;; inc = makeStatic @(N -> N) (3, 4) (\x -> case x of { N i -> N (i +# 1#) }) (K 1)
  ,(top "inc" (sp-t fn-t)
     (lambda ()
       (static fn-t 3 4
               (let* ([x (fresh!)] [x1 (fresh!)] [i (fresh!)])
                 (lam (list (id "x" x n-t 'lifted))
                   (case-of (loc "x" x) (id "x1" x1 n-t 'lifted) n-t
                     (list (alt-con (lib "N") (list (id "i" i int-u 'int))
                             (n-of (prim "+#" (loc "i" i) (int 1)))))))))))
  ;; count = case hs_spt_key_count realWorld# of { (# s, c #) -> N (int32ToInt# c) }
  ,(top "count" n-t
     (lambda ()
       (bind (lambda () (app (ccall "hs_spt_key_count" count-t) rw))
             int32-u 'int32 int32-rr n-t
         (lambda (s c) (n-of (prim "int32ToInt#" c))))))
  ;; byLiteral: lookup by K1's key, written as literals, before
  ;; anything forced inc; then the function applied to N 41#
  ,(top "byLiteral" r-t
     (lambda ()
       (lookup rw (w64 inc-k1) (w64 inc-k2) r-t
         (lambda (s r)
           (deref r fn-t
             (lambda (sp)
               (open-ptr (lambda () sp) fn-t r-t
                 (lambda (k1 k2 f) (ok (app f (nn 41)))))))))))
  ;; found: lookup by ptr's own key, then the value out of the
  ;; StaticPtr found
  ,(top "found" r-t
     (lambda ()
       (open-ptr (lambda () (gvar (me "ptr"))) n-t r-t
         (lambda (k1 k2 v)
           (lookup rw k1 k2 r-t
             (lambda (s r)
               (deref r n-t
                 (lambda (sp)
                   (open-ptr (lambda () sp) n-t r-t
                     (lambda (k1 k2 w) (ok w)))))))))))
  ;; missing: the key (0, 0) is not there, so Dflt
  ,(top "missing" r-t
     (lambda ()
       (lookup rw (w64 0) (w64 0) r-t
         (lambda (s r)
           (deref r n-t (lambda (sp) (ok (nn 0))))))))
  ;; sameIndex: two lookups of ptr's key give the same Addr#
  ,(top "sameIndex" n-t
     (lambda ()
       (open-ptr (lambda () (gvar (me "ptr"))) n-t n-t
         (lambda (k1 k2 v)
           (lookup rw k1 k2 n-t
             (lambda (s r1)
               (lookup s k1 k2 n-t
                 (lambda (s r2) (n-of (prim "eqAddr#" r1 r2))))))))))
  ;; keys: hs_spt_keys into 2 slots gives 2, and the first block
  ;; holds ptr's key: Ok (N 2#), else Caught
  ,(top "keys" r-t
     (lambda ()
       (open-ptr (lambda () (gvar (me "ptr"))) n-t r-t
         (lambda (k1 k2 v)
           (bind (lambda () (prim "newPinnedByteArray#" (tyarg rw-t) (int 16) rw))
                 mba-rw 'unlifted unlifted-rr r-t
             (lambda (s mba)
               (let-addr (lambda () (prim "mutableByteArrayContents#" (tyarg rw-t) mba))
                         r-t
                 (lambda (a)
                   (bind (lambda ()
                           (app (ccall "hs_spt_keys" keys-t)
                                a (prim "intToInt32#" (int 2)) s))
                         int32-u 'int32 int32-rr r-t
                     (lambda (s m)
                       (bind (lambda ()
                               (prim "readAddrArray#" (tyarg rw-t) mba (int 0) s))
                             addr-t 'addr addr-rr r-t
                         (lambda (s p)
                           (then (lambda () (touch mba s)) r-t
                             (lambda (s) (check-key p k1 k2 m))))))))))))))))
