;;; (vhc backend ir-iface): the .vbi from the IR (spec §9.2, D216).
;;; The header fields and the refs. tests/unit/lower.ss checks that
;;; its binders and tycons are the Core-only iface's.
(import (chezscheme) (tests harness) (tests unit-util) (tests iface-stubs)
        (only (vhc core read) read-core-file)
        (only (vhc backend lower) lower-vcore try-lower-vcore)
        (vhc backend ir-iface)
        (only (vhc backend core-iface) vcore->iface)
        (only (vhc backend iface) print-iface)
        (prefix (ychr ground-types iface) iface:)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types lower) lower:))

;; The vcore at path. It must read.
(define (read-vcore path)
  (let-values ([(v diags) (read-core-file path)])
    (unless v (error 'read-vcore "does not read" path))
    v))

;; The iface of the fixture at path, lowered whole.
(define (iface-of path)
  (ir->iface (lower-with-stubs (read-vcore path)) 7 9))

;; The refs of x as (unit module static).
(define (refs x)
  (map (lambda (r)
         (let ([d (iface:ref-dep r)])
           (list (core:dep-unit d) (core:dep-module d) (iface:ref-static r))))
       (iface:iface-refs x)))

(define (gi m static?) (list "ghc-internal" (string-append "GHC.Internal." m) static?))

(define (golden m) (string-append "tests/core/golden/main/" m ".vcore"))

;;; The header fields

(let ([x (iface-of (golden "Decls"))])
  (check-equal! "unit" "main" (iface:iface-unit x))
  (check-equal! "module" "Decls" (iface:iface-module x))
  (check-equal! "level" 1 (iface:iface-level x))
  (check-equal! "core_hash" 7 (iface:iface-core_hash x))
  (check-equal! "runtime" 9 (iface:iface-runtime x)))

;;; Refs

;; Decls: the $krep and $tc tops are static cons with fields that name
;; GHC.Internal.Types' tops (krep$*, $tcInt, ...): a static ref. The
;; others are only used in code or as con names.
(check-equal! "Decls refs"
              (list (gi "Maybe" #f) (gi "Num" #f) (gi "Tuple" #f) (gi "Types" #t)
                    (gi "Word" #f))
              (refs (iface-of (golden "Decls"))))
(check-equal! "Facts refs"
              (list (gi "Base" #f) (gi "Bignum.Integer" #f) (gi "CString" #f)
                    (gi "Classes" #f) (gi "Maybe" #f) (gi "Num" #f) (gi "Show" #f)
                    (gi "Types" #t))
              (refs (iface-of (golden "Facts"))))
;; Ext.Lib's $fNamedBool is a static C:Named with $fShowBool in a
;; field: Show is a static ref. C:Show only names a con: not static.
(check-equal! "Ext.Lib refs"
              (list (gi "CString" #f) (gi "Show" #t) (gi "Types" #t))
              (refs (iface-of (golden "Ext.Lib"))))
;; data.vcore builds and matches DataLib's P: a con name, not static.
;; main:Probe.tick is called from code. No static con of data.vcore
;; names another module's top.
(check-equal! "data.vcore refs"
              (list (gi "Types" #f) (list "main" "DataLib" #f) (list "main" "Probe" #f))
              (refs (iface-of "tests/codegen/data.vcore")))
;; The module itself is never a ref. :Main.main gives no binder, but
;; what it uses is a ref: runMainIO's TopHandler.
(check-equal! "Main refs"
              (list (gi "CString" #f) (gi "System.IO" #f) (gi "TopHandler" #f)
                    (gi "Types" #f))
              (refs (iface-of (golden "Main"))))

;; Every fixture that lowers whole: refs sorted, one per module, never
;; GHC.Internal.Prim nor the module itself. Its binders and tycons are
;; the Core-only iface's (D216; lower.ss checks each golden entry by
;; entry too).
;; The IR of v, or #f when it does not lower.
(define (lowers v)
  (let ([r (try-lower-with-stubs v)])
    (if (lower:lowered? r) (lower:lowered-ir r) #f)))

;; The binder and tycon lines of the iface x.
(define (iface-entries x)
  (filter (lambda (l) (or (starts-with? l "(binder ") (starts-with? l "(tycon ")))
          (split-lines (call-with-string-output-port
                        (lambda (out) (print-iface out x))))))

(define (dep<? a b)
  (or (string<? (car a) (car b))
      (and (string=? (car a) (car b)) (string<? (cadr a) (cadr b)))))

(define (sorted-unique? rs)
  (or (null? rs) (null? (cdr rs))
      (and (dep<? (car rs) (cadr rs)) (sorted-unique? (cdr rs)))))

(define (vcores dir)
  (map (lambda (f) (string-append dir "/" f))
       (filter (lambda (f) (string=? (path-extension f) "vcore"))
               (list-sort string<? (directory-list dir)))))

(let ([n 0])
  (for-each
   (lambda (path)
     (let* ([v (read-vcore path)]
            [m (lowers v)])
       (when m
         (set! n (+ n 1))
         (let* ([x (ir->iface m 0 0)]
                [rs (refs x)])
           (check! (string-append path ": refs sorted, one per module")
                   (sorted-unique? rs))
           (check-equal! (string-append path ": no Prim, not itself") '()
                         (filter (lambda (r)
                                   (or (string=? (cadr r) "GHC.Internal.Prim")
                                       (and (string=? (car r) (iface:iface-unit x))
                                            (string=? (cadr r) (iface:iface-module x)))))
                                 rs))
           (check-equal! (string-append path ": as the Core-only iface")
                         (iface-entries (vcore->iface v 0 0)) (iface-entries x))))))
   (append (vcores "tests/core/golden/main") (vcores "tests/lower")
           (vcores "tests/codegen")))
  (check! (format "refs: ~a modules checked" n) (> n 40)))

;;; Binders

;; :Main.main is not a binder; Main's main is.
(check-equal! "Main binders" '("$trModule" "main")
              (map iface:binder-occ (iface:iface-binders (iface-of (golden "Main")))))
;; Facts' $cm2 = $dmm2 @T $fTwoT: a pap with 1 param left.
(check-equal! "Facts $cm2: static_pap 1" 1
              (iface:static_pap-arity
               (iface:binder-kind
                (find (lambda (b) (string=? (iface:binder-occ b) "$cm2"))
                      (iface:iface-binders (iface-of (golden "Facts")))))))
