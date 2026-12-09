;;; The source of tests/codegen/labels.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; Label literals (S05.T01c): tests/unit/codegen.ss compiles it,
;;; loads it and calls the tops.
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
;; Ptr @Int e
(define (ptr e) (app (gvar (me "Ptr")) (tyarg int-t) e))
;; A top fun \i -> body of type Int# -> res, i an Int#
(define (int-fun occ res body)
  `(nonrec (id ,(me occ) ,(arr int-u res) lifted #f)
     ,(lam (list (id "i" 0 int-u 'int)) body)))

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
  ;; user = \i -> indexInt8OffAddr# (plusAddr# &RtsFlags 392#) i: the
  ;; TraceFlags bytes (user is at 11)
  ,(int-fun "user" int8-u
            (app (prim "indexInt8OffAddr#")
                 (app (prim "plusAddr#") (label "RtsFlags" 'isdata) (int 392))
                 (loc "i" 0)))
  ;; caps = \i -> indexWord32OffAddr# &enabled_capabilities i
  ,(int-fun "caps" word32-u
            (app (prim "indexWord32OffAddr#") (label "enabled_capabilities" 'isdata)
                 (loc "i" 0)))
  ;; pfree = \i -> &free: libc's free
  ,(int-fun "pfree" addr-u (label "free" 'isfunction))
  ;; flags = Ptr @Int &RtsFlags: a caf, RtsFlags again
  ,(top-bind (me "flags") (ptr-t int-t) (ptr (label "RtsFlags" 'isdata)))
  ;; pmissing = Ptr @Int &vhc_no_such_label: loads, raises when forced
  ,(top-bind (me "pmissing") (ptr-t int-t) (ptr (label "vhc_no_such_label" 'isfunction)))
  ;; pbt = Ptr @Int &backtraceFree: an rts: procedure, no C address
  ,(top-bind (me "pbt") (ptr-t int-t) (ptr (label "backtraceFree" 'isfunction)))
  ;; pext = \i -> &vhc_label_probe: the cc test loads it after the module
  ,(int-fun "pext" addr-u (label "vhc_label_probe" 'isfunction)))
