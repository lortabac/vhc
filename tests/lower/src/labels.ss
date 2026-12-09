;;; The source of tests/lower/labels.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;;
;;; Label literals (&sym, S05.T01c): each is a lit atom. A top that
;;; holds one is a caf, not a static con (Note [Label atoms] in (vhc
;;; backend rep)). tests/unit/lower.ss checks the IR.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Labels" occ))
(define addr-u (prim-t "Addr#"))
(define int8-u (prim-t "Int8#"))
(define word32-u (prim-t "Word32#"))
(define (rep-t occ) `(tprom ,(types-name occ)))
(define (primop occ ty) `(extid ,(prim-name occ) ,ty lifted primop))
(define (ptr-t a) `(tcon ,(me "Ptr") ,a))
(define (prim occ) (gvar (prim-name occ)))
(define (label name fod) `(lit (label ,name ,fod)))
;; Ptr @ty e
(define (ptr ty e) (app (gvar (me "Ptr")) (tyarg ty) e))
;; \i -> body, i an Int#
(define (int-fun body) (lam (list (id "i" 0 int-u 'int)) body))

`((vhc-core 2)
  (header "main" "Labels" (flags 1 () ()) () () #t)
  ;; data Ptr a = Ptr Addr#: a box
  ,(data (me "Ptr") (list (tcb "a" 0))
         (list (con (me "Ptr") 1 (ptr-t (tv "a" 0)) `((,addr-u addr)))))
  ,@(sorted-extids
     (list (primop "indexInt8OffAddr#" (arrs addr-u int-u int8-u))
           (primop "indexWord32OffAddr#" (arrs addr-u int-u word32-u))
           (primop "plusAddr#" (arrs addr-u int-u addr-u))))
  ,@(sorted-extdecls
     (append ghc-extdecls
             (as-extdecls
              (list `(prim ,(prim-name "Addr#") () ,(prim-t "TYPE" addr-rr))
                    `(prim ,(prim-name "Int8#") () ,(prim-t "TYPE" (rep-t "Int8Rep")))
                    `(prim ,(prim-name "Word32#") () ,(prim-t "TYPE" (rep-t "Word32Rep")))))))
  ;; flags = Ptr @Int &RtsFlags: a caf
  ,(top-bind (me "flags") (ptr-t int-t) (ptr int-t (label "RtsFlags" 'isdata)))
  ;; finalizerFree = /\a. Ptr @a &free: a caf, as base's
  ,(top-bind (me "finalizerFree") (forall "a" 0 type-lifted (ptr-t (tv "a" 0)))
             (lam (list (tybndr "a" 1 type-lifted))
                  (ptr (tv "a" 1) (label "free" 'isfunction))))
  ;; caps = \i -> indexWord32OffAddr# &enabled_capabilities i: a prim arg
  (nonrec (id ,(me "caps") ,(arr int-u word32-u) lifted #f)
    ,(int-fun (app (prim "indexWord32OffAddr#") (label "enabled_capabilities" 'isdata)
                   (loc "i" 0))))
  ;; user = \i -> indexInt8OffAddr# (plusAddr# &RtsFlags 392#) i:
  ;; RtsFlags again, one resolver
  (nonrec (id ,(me "user") ,(arr int-u int8-u) lifted #f)
    ,(int-fun (app (prim "indexInt8OffAddr#")
                   (app (prim "plusAddr#") (label "RtsFlags" 'isdata) (int 392))
                   (loc "i" 0))))
  ;; freeAgain = \i -> Ptr @Int &free: free again, in a fun
  (nonrec (id ,(me "freeAgain") ,(arr int-u (ptr-t int-t)) lifted #f)
    ,(int-fun (ptr int-t (label "free" 'isfunction))))
  ;; flagsFn = \i -> &RtsFlags as a function: another resolver
  (nonrec (id ,(me "flagsFn") ,(arr int-u addr-u) lifted #f)
    ,(int-fun (label "RtsFlags" 'isfunction)))
  ;; castFlags = Ptr @Int (&RtsFlags |> co): a cast label, still a caf
  ,(top-bind (me "castFlags") (ptr-t int-t)
             (ptr int-t `(cast ,(label "RtsFlags" 'isdata)
                               (co representational ,addr-u ,addr-u))))
  ;; mk = \a i -> Ptr @Int a: an own fun of 2 params
  (nonrec (id ,(me "mk") ,(arrs addr-u int-u (ptr-t int-t)) lifted #f)
    ,(lam (list (id "a" 0 addr-u 'addr) (id "i" 1 int-u 'int))
          (ptr int-t (loc "a" 0))))
  ;; papFlags = mk &RtsFlags: would be a static pap, a caf
  ,(top-bind (me "papFlags") (arr int-u (ptr-t int-t))
             (app (gvar (me "mk")) (label "RtsFlags" 'isdata))))
