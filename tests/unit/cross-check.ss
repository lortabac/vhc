;;; (vhc backend cross-check) (spec §9.2, §14 item 25, D216): data.vcore
;;; against DataLib's real iface, with one extid or extdecl changed at
;;; a time; the goldens against their real main ifaces; and
;;; arity-mismatch? of (vhc backend lower-env). tests/unit/vhc-backend.ss
;;; runs the mismatch and stale-interface cases through the CLI.
(import (chezscheme) (tests harness) (tests unit-util) (tests iface-stubs)
        (vhc std) (vhc match)
        (only (vhc core read) read-core-file)
        (vhc backend cross-check)
        (only (vhc backend imports) ifaces->imports tycons->imports)
        (only (vhc backend ir-iface) ir->iface)
        (only (vhc backend lower-env) make-type-env arity-mismatch?)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types core_file) cf:)
        (prefix (ychr ground-types iface) iface:))

(define (read-vcore path)
  (let-values ([(v diags) (read-core-file path)])
    (unless v (error 'read-vcore "does not read" path))
    v))

(define (golden m) (string-append "tests/core/golden/main/" m ".vcore"))

;; Imports with only the built-in Prim, for make-type-env.
(define no-imports (tycons->imports '()))

;; The iface of the vcore v, lowered against its stubs.
(define (real-iface v) (ir->iface (lower-with-stubs v) 0 0))

;; The stubs of v, but the iface of module mname is x.
(define (stubs-but v mname x)
  (cons x (filter (lambda (y) (not (string=? (iface:iface-module y) mname)))
                  (stub-ifaces (list v)))))

;;; data.vcore against DataLib

(define data (read-vcore "tests/codegen/data.vcore"))
(define lib (real-iface (read-vcore "tests/codegen/datalib.vcore")))

;; The problems of v, a changed data.vcore, against DataLib's iface x
;; (lib by default) and v's stubs for the rest. The ifaces are taken
;; as read from dir d.
(define problems
  (case-lambda
    [(v) (problems v lib)]
    [(v x) (cross-check v (ifaces->imports v "d" (stubs-but v "DataLib" x)))]))

(check-equal! "data: no problem" '() (problems data))

(define (prim occ) (core:make-e "ghc-internal" "GHC.Internal.Prim" occ))
(define (types occ) (core:make-e "ghc-internal" "GHC.Internal.Types" occ))
(define (lib-name occ) (core:make-e "main" "DataLib" occ))
(define (tcon name) (core:make-tcon name '()))
(define (arr a b) (core:make-arrow core:tt core:many a b))
(define int-t (tcon (prim "Int#")))
(define int-box (tcon (types "Int")))
(define p-t (tcon (lib-name "P")))

;; data with one more extid.
(define (with-extid name ty rep kind)
  (cf:vcore-with-extids data
                        (append (cf:vcore-extids data)
                                (list (core:make-extid name ty rep kind)))))

(define (lib-problem what)
  (list (string-append "interface mismatch with d/main/DataLib.vbi: " what)))
(define (prim-problem what)
  (list (string-append "interface mismatch with the built-in GHC.Internal.Prim: " what)))

;; sumP :: P -> Int# is fun 1 in DataLib.
(check-equal! "extid: sumP fits" '()
              (problems (with-extid (lib-name "sumP") (arr p-t int-t) core:lifted
                                    core:vanilla)))
(check-equal! "extid: classop is checked as vanilla"
              (lib-problem "main:DataLib.sumP: rep int here, lifted in the interface")
              (problems (with-extid (lib-name "sumP") (arr p-t int-t) core:int
                                    core:classop)))
(check-equal! "extid: REP changed"
              (lib-problem "main:DataLib.sumP: rep int here, lifted in the interface")
              (problems (with-extid (lib-name "sumP") (arr p-t int-t) core:int
                                    core:vanilla)))
(check-equal! "extid: no binder"
              (lib-problem "main:DataLib.nope: no binder in the interface")
              (problems (with-extid (lib-name "nope") int-box core:lifted core:vanilla)))
(check-equal! "extid: a data result with fewer arrows"
              (lib-problem
               "main:DataLib.sumP: fun 1 in the interface does not fit its type")
              (problems (with-extid (lib-name "sumP") int-box core:lifted core:vanilla)))
(check-equal! "extid: a data result after the arrows fits" '()
              (problems (with-extid (lib-name "sumP") (arr p-t p-t) core:lifted
                                    core:vanilla)))
(check-equal! "extid: a worker is not checked" '()
              (problems (with-extid (lib-name "nope") int-box core:lifted core:worker)))

;; Prim's iface is the table's.
(check-equal! "Prim: unknown value"
              (prim-problem
               "ghc-internal:GHC.Internal.Prim.fooBar#: no binder in the interface")
              (problems (with-extid (prim "fooBar#") int-t core:int core:vanilla)))
(check-equal! "Prim: a primop of another arity"
              (prim-problem
               (string-append "ghc-internal:GHC.Internal.Prim.+#: fun 2 in the interface"
                              " does not fit its type"))
              (cross-check (cf:vcore-with-extids
                            data
                            (map (lambda (x)
                                   (if (string=? (core:e-occ (core:extid-name x)) "+#")
                                       (core:extid-with-type x (arr int-t int-t))
                                       x))
                                 (cf:vcore-extids data)))
                           (ifaces->imports data "d" (stubs-but data "DataLib" lib))))
(check-equal! "Prim: a primop not in the table (SIMD) is skipped" '()
              (problems (with-extid (prim "fooVec#") (arr int-t int-t) core:lifted
                                    core:primop)))
(check-equal! "Prim: realWorld# is unlifted zero" '()
              (problems (with-extid (prim "realWorld#") int-t core:zero core:vanilla)))

;;; Extdecls: DataLib.P changed

(define (p-extdecl? x)
  (match (core:extdecl-decl x)
    [(core:data name _ _ _) (string=? (core:e-occ name) "P")]
    [else #f]))

(define p-decl (core:extdecl-decl (find p-extdecl? (cf:vcore-extdecls data))))
(define p-con (car (core:data-cons p-decl)))

;; data with P's extdecl decl made by f from the old one.
(define (with-p f)
  (cf:vcore-with-extdecls data
                          (map (lambda (x)
                                 (if (p-extdecl? x) (core:make-extdecl (f p-decl)) x))
                               (cf:vcore-extdecls data))))

;; data with P's con made by f from the old one.
(define (with-p-con f)
  (with-p (lambda (d) (core:data-with-cons d (list (f p-con))))))

;; The con with its k-th reparg (from 0) made by f.
(define (with-reparg c k f)
  (core:con-with-repargs c (let loop ([as (core:con-repargs c)] [i 0])
                             (cond
                               [(null? as) '()]
                               [(= i k) (cons (f (car as)) (cdr as))]
                               [else (cons (car as) (loop (cdr as) (+ i 1)))]))))

(check-equal! "decl: con name"
              (lib-problem "main:DataLib.P: constructor 1 is Q here, P in the interface")
              (problems (with-p-con (lambda (c) (core:con-with-name c (lib-name "Q"))))))
(check-equal! "decl: tag"
              (lib-problem "main:DataLib.P: tag 2 here, 1 in the interface")
              (problems (with-p-con (lambda (c) (core:con-with-tag c 2)))))
(check-equal! "decl: field count"
              (lib-problem "main:DataLib.P: fields: 1 here, 2 in the interface")
              (problems (with-p-con
                         (lambda (c)
                           (core:con-with-repargs c (list (car (core:con-repargs c))))))))
(check-equal! "decl: strict mark"
              (lib-problem
               "main:DataLib.P: field 2 strict #t here, #f in the interface")
              (problems (with-p-con
                         (lambda (c)
                           (with-reparg c 1
                                        (lambda (a) (core:reparg-with-strict a #t)))))))
(check-equal! "decl: field rep"
              (lib-problem
               "main:DataLib.P: field 1 rep int here, lifted in the interface")
              (problems (with-p-con
                         (lambda (c)
                           (with-reparg
                            c 0 (lambda (a) (core:reparg-with-rep a core:int)))))))
;; A field TYPE change that keeps the reps is not seen: the uids are
;; not compared (Note [Cross-check]).
(check-equal! "decl: field TYPE, same reps" '()
              (problems (with-p-con
                         (lambda (c)
                           (with-reparg
                            c 0 (lambda (a) (core:reparg-with-type a p-t)))))))
;; A type var named apart in the importer's view (TrApp's a1 for a in
;; the boot store) changes the uid but no problem.
(check-equal! "decl: another uid only" '()
              (problems data
                        (iface:iface-with-tycons
                         lib
                         (map (lambda (t)
                                (iface:tycon-with-cons
                                 t
                                 (map (lambda (d)
                                        (if (iface:record? (iface:dcon-repr d))
                                            (iface:dcon-with-repr
                                             d (iface:make-record "x"))
                                            d))
                                      (iface:tycon-cons t))))
                              (iface:iface-tycons lib)))))
(check-equal! "decl: two cons"
              (lib-problem "main:DataLib.P: constructors: 2 here, 1 in the interface")
              (problems (with-p (lambda (d)
                                  (core:data-with-cons
                                   d (list p-con (core:con-with-tag p-con 2)))))))
(check-equal! "decl: dkind"
              (lib-problem "main:DataLib.P: newtype here, data in the interface")
              (problems (with-p (lambda (d)
                                  (core:make-newtype (core:data-name d) '()
                                                     (core:data-kind d) p-con
                                                     (lib-name "N:P"))))))
(check-equal! "decl: no tycon"
              (lib-problem "main:DataLib.Nope: no tycon in the interface")
              (problems (with-p (lambda (d) (core:data-with-name d (lib-name "Nope"))))))
(check-equal! "decl: a family has no facts" '()
              (problems (with-p (lambda (d)
                                  (core:make-family (lib-name "Nope") '()
                                                    (core:data-kind d))))))

;; UNARY: the importer's class is unary (an erased con), the iface's
;; class has a record.
(let* ([lib-class
        (iface:iface-with-tycons
         lib
         (map (lambda (t)
                (if (string=? (iface:tycon-occ t) "P")
                    (iface:tycon-with-dkind t iface:class)
                    t))
              (iface:iface-tycons lib)))]
       [v (with-p (lambda (d)
                    (core:make-class (core:data-name d) '() (core:data-kind d) 0 p-con
                                     #t)))]
       [ps (problems v lib-class)])
  (check-equal! "decl: unary, one problem" 1 (length ps))
  (check-equal! "decl: unary, the repr"
                (string-append "interface mismatch with d/main/DataLib.vbi:"
                               " main:DataLib.P:"
                               " repr erased here, record in the interface")
                (car ps)))

;;; The goldens against their real main ifaces

;; The problems of golden module m against golden lib's real iface.
(define (golden-problems m lib-m)
  (let ([v (read-vcore (golden m))])
    (cross-check v (ifaces->imports
                    v "d" (stubs-but v lib-m (real-iface (read-vcore (golden lib-m))))))))

(check-equal! "golden Ext against Ext.Lib" '() (golden-problems "Ext" "Ext.Lib"))
(check-equal! "golden ImpSpec against ImpSpec.Lib" '()
              (golden-problems "ImpSpec" "ImpSpec.Lib"))
(check-equal! "golden ImpSpec0 against ImpSpec.Lib" '()
              (golden-problems "ImpSpec0" "ImpSpec.Lib"))

;;; arity-mismatch?

;; The TYPE of the own top occ of v.
(define (top-type v occ)
  (let loop ([bs (cf:vcore-binds v)])
    (cond
      [(null? bs) (error 'top-type "no such top" occ)]
      [else
       (match (car bs)
         [(core:nonrec (core:id name ty _ _) _)
          (if (string=? (core:e-occ name) occ) ty (loop (cdr bs)))]
         [else (loop (cdr bs))])])))

;; Reps.nested takes one tuple of 3 leaves: fun 3.
(let* ([reps (read-vcore (golden "Reps"))]
       [env (make-type-env reps no-imports)]
       [ty (top-type reps "nested")])
  (check-equal! "arity: a tuple param, fun 3" #f (arity-mismatch? env ty 3))
  (check-equal! "arity: a tuple param straddles 2" #t (arity-mismatch? env ty 2))
  (check-equal! "arity: a tuple param straddles 1" #t (arity-mismatch? env ty 1)))

;; Main.main :: IO (): IO is a newtype of a function, so any arity is
;; not known to be wrong.
(let* ([m (read-vcore (golden "Main"))]
       [env (make-type-env m no-imports)]
       [ty (top-type m "main")])
  (check-equal! "arity: IO (), fun 1" #f (arity-mismatch? env ty 1))
  (check-equal! "arity: IO (), fun 2" #f (arity-mismatch? env ty 2)))

(let ([env (make-type-env data no-imports)])
  (check-equal! "arity: Int, fun 0" #f (arity-mismatch? env int-box 0))
  (check-equal! "arity: Int, fun 1" #t (arity-mismatch? env int-box 1))
  (check-equal! "arity: State# is one param" #f
                (arity-mismatch? env
                                 (arr (core:make-tcon (prim "State#")
                                                      (list (tcon (prim "RealWorld"))))
                                      int-t)
                                 1))
  (check-equal! "arity: a type var is not known" #f
                (arity-mismatch? env (core:make-tv (core:make-l "a" 0)) 2)))

;;; nospec (S04.T06c): GHC wires it in with no binder anywhere, so its
;;; extid is skipped. Another GHC.Internal.Magic extid with no binder
;;; is still a problem.
(let* ([xcall (read-vcore "tests/codegen/xcall.vcore")]
       [magic (find (lambda (x) (string=? (iface:iface-module x) "GHC.Internal.Magic"))
                    (stub-ifaces (list xcall)))]
       [bare (iface:iface-with-binders magic '())]
       [run (lambda (v)
              (cross-check v (ifaces->imports v "d"
                                              (stubs-but v "GHC.Internal.Magic" bare))))]
       [lazy (core:make-e "ghc-internal" "GHC.Internal.Magic" "lazy")])
  (check-equal! "nospec: no binder, no problem" '() (run xcall))
  (check-equal! "lazy: no binder, a problem"
                (list (string-append "interface mismatch with"
                                     " d/ghc-internal/GHC.Internal.Magic.vbi:"
                                     " ghc-internal:GHC.Internal.Magic.lazy:"
                                     " no binder in the interface"))
                (run (cf:vcore-with-extids
                      xcall
                      (cons (core:make-extid lazy (arr int-box int-box) core:lifted
                                             core:vanilla)
                            (cf:vcore-extids xcall))))))
