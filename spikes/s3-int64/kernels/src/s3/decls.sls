;;; Shared parts of the S3 kernel sources (spike S3, S06.T02): the
;;; prim types core-src lacks, primop extids, and a small language
;;; that turns loop bodies into Core.
;;; The sources import it; regen.sh puts kernels/src on the libdirs
;;; (no object is written: compile-imported-libraries is off).
;;;
;;; The language (expr):
;;;   x                      a local
;;;   N                      an Int# literal
;;;   (lit REP V)            a literal of rep word, word64, int64,
;;;                          float or double (V exact)
;;;   (prim "op#" e ...)     a primop call
;;;   (call "f" e ...)       a call of a top of this module
;;;   (gv "x")               a top of this module, as a value
;;;   (con-app NAME e ...)   a con (its worker) applied
;;;   (let ((x REP e) ...) body)
;;;                          strict lets, in order: case e of x
;;;                          { DEFAULT -> ... }
;;;   (if c a b)             c an Int#: case c of { DEFAULT -> a;
;;;                          0# -> b }
;;;   (case* e REP alt ...)  alt: (default e), (int N e) or
;;;                          (con NAME ((x REP) ...) e)
;;; REP names a type and a binder rep: int, word, w64, i64, float,
;;; double, ba (ByteArray#), boxed (Int), ilist ([Int]), or
;;; (lifted TYPE) for a module's own type.
;;; Every binder gets the next serial of its top: params first.
(library (s3 decls)
  (export
    ;; Types and decls
    word-u word64-u int64-u float-u double-u ba-u
    s3-prim-decls op-extids
    ;; The language
    set-module! me deftop!)
  (import (chezscheme) (tests core-src))

  ;;; Types

  (define (rep-prom occ) `(tprom ,(types-name occ)))
  (define (prim-decl occ rr) `(prim ,(prim-name occ) () ,(prim-t "TYPE" rr)))

  ;; The unlifted prim types: Word#, Word64#, Int64#, Float#, Double#,
  ;; ByteArray#.
  (define word-u (prim-t "Word#"))
  (define word64-u (prim-t "Word64#"))
  (define int64-u (prim-t "Int64#"))
  (define float-u (prim-t "Float#"))
  (define double-u (prim-t "Double#"))
  (define ba-u (prim-t "ByteArray#"))

  ;; The prim types that core-src's prim-decls lacks.
  (define s3-prim-decls
    (list (prim-decl "Word#" (rep-prom "WordRep"))
          (prim-decl "Word64#" (rep-prom "Word64Rep"))
          (prim-decl "Int64#" (rep-prom "Int64Rep"))
          (prim-decl "Float#" (rep-prom "FloatRep"))
          (prim-decl "Double#" (rep-prom "DoubleRep"))
          (prim-decl "ByteArray#" `(tprom ,(types-name "BoxedRep")
                                     ,(rep-prom "Unlifted")))))

  ;; (type . binder rep) of a REP keyword.
  (define (rep-info r)
    (cond
      [(pair? r) (cons (cadr r) 'lifted)]
      [else
       (case r
         [(int) (cons int-u 'int)]
         [(word) (cons word-u 'word)]
         [(w64) (cons word64-u 'word64)]
         [(i64) (cons int64-u 'int64)]
         [(float) (cons float-u 'float)]
         [(double) (cons double-u 'double)]
         [(ba) (cons ba-u 'unlifted)]
         [(boxed) (cons int-t 'lifted)]
         [(ilist) (cons (list-t int-t) 'lifted)]
         [else (error 'rep-info "unknown rep" r)])]))

  (define (rep-type r) (car (rep-info r)))

  ;;; Primops: arg reps and result rep, as REP keywords

  (define op-table
    '(("+#" int int int) ("-#" int int int) ("*#" int int int)
      ("quotInt#" int int int) ("remInt#" int int int)
      ("andI#" int int int) ("orI#" int int int) ("xorI#" int int int)
      ("notI#" int int)
      ("uncheckedIShiftL#" int int int) ("uncheckedIShiftRA#" int int int)
      ("uncheckedIShiftRL#" int int int)
      ("==#" int int int) ("/=#" int int int) ("<#" int int int)
      ("<=#" int int int) (">#" int int int) (">=#" int int int)
      ("plusWord#" word word word) ("minusWord#" word word word)
      ("timesWord#" word word word) ("quotWord#" word word word)
      ("remWord#" word word word) ("and#" word word word) ("not#" word word)
      ("uncheckedShiftL#" word int word) ("uncheckedShiftRL#" word int word)
      ("geWord#" word word int) ("leWord#" word word int)
      ("word2Int#" word int)
      ("plusWord64#" w64 w64 w64) ("timesWord64#" w64 w64 w64)
      ("xor64#" w64 w64 w64) ("and64#" w64 w64 w64) ("or64#" w64 w64 w64)
      ("not64#" w64 w64)
      ("uncheckedShiftL64#" w64 int w64) ("uncheckedShiftRL64#" w64 int w64)
      ("intToInt64#" int i64) ("int64ToWord64#" i64 w64) ("word64ToWord#" w64 word)
      ("indexIntArray#" ba int int) ("indexWordArray#" ba int word)
      ("indexWord64Array#" ba int w64)
      ("plusFloat#" float float float) ("minusFloat#" float float float)
      ("timesFloat#" float float float) ("gtFloat#" float float int)
      ("int2Float#" int float)
      ("+##" double double double) ("-##" double double double)
      ("*##" double double double) (">##" double double int)
      ("int2Double#" int double)))

  ;; The primop extids of occs, sorted.
  (define (op-extids occs)
    (sorted-extids
     (map (lambda (occ)
            (let ([p (assoc occ op-table)])
              (unless p (error 'op-extids "no type for" occ))
              `(extid ,(prim-name occ) ,(apply arrs (map rep-type (cdr p))) lifted
                      primop)))
          occs)))

  ;;; The language

  ;; The module the tops go in. A source sets it first: the name is in
  ;; every top and every call, so passing it around would add noise.
  (define module-name "")
  (define (set-module! m) (set! module-name m))

  ;; The Core name of occ in the module.
  (define (me occ) (main-name module-name occ))

  ;; The next serial of the current top.
  (define serial 0)
  (define (next-serial!)
    (let ([n serial])
      (set! serial (+ serial 1))
      n))

  ;; A new binder of x (a symbol) with REP r: (binder . env entry).
  (define (bind! x r)
    (let* ([n (next-serial!)]
           [occ (symbol->string x)]
           [info (rep-info r)])
      (cons (id occ n (car info) (cdr info)) (cons x (cons occ n)))))

  ;; map, in order: bind! numbers binders as they come, and Chez's
  ;; map may call f in any order.
  (define (map-in-order f xs)
    (let loop ([xs xs] [acc '()])
      (if (null? xs) (reverse acc) (loop (cdr xs) (cons (f (car xs)) acc)))))

  ;; e in env (an alist x -> (occ . serial)) as Core, of type ty.
  (define (compile-expr e env ty)
    (cond
      [(symbol? e)
       (let ([p (assq e env)])
         (unless p (error 'compile-expr "unbound" e))
         (loc (cadr p) (cddr p)))]
      [(and (integer? e) (exact? e)) (int e)]
      [(pair? e)
       (case (car e)
         [(lit) `(lit (num ,(cadr e) ,(caddr e)))]
         [(prim) (apply app (gvar (prim-name (cadr e))) (compile-args (cddr e) env))]
         [(call) (apply app (gvar (me (cadr e))) (compile-args (cddr e) env))]
         [(gv) (gvar (me (cadr e)))]
         [(con-app)
          (if (null? (cddr e))
              (gvar (cadr e))
              (apply app (gvar (cadr e)) (compile-args (cddr e) env)))]
         [(let) (compile-let (cadr e) (caddr e) env ty)]
         [(if)
          (compile-expr `(case* ,(cadr e) int (default ,(caddr e)) (int 0 ,(cadddr e)))
                        env ty)]
         [(case*) (compile-case (cadr e) (caddr e) (cdddr e) env ty)]
         [else (error 'compile-expr "unknown form" e)])]
      [else (error 'compile-expr "bad expr" e)]))

  ;; The args of an app, in order.
  (define (compile-args args env)
    (map-in-order (lambda (a) (compile-expr a env #f)) args))

  ;; The binders of params ((x REP) ...), in order.
  (define (bind-all! params)
    (map-in-order (lambda (p) (bind! (car p) (cadr p))) params))

  (define (compile-let binds body env ty)
    (if (null? binds)
        (compile-expr body env ty)
        (let* ([b (car binds)]
               [rhs (compile-expr (caddr b) env (rep-type (cadr b)))]
               [new-binder (bind! (car b) (cadr b))])
          (case-of rhs (car new-binder) ty
            (list (alt-default
                   (compile-let (cdr binds) body (cons (cdr new-binder) env) ty)))))))

  ;; The case binder's occ is cb in every case (it is never used).
  (define (compile-case scrut r alts env ty)
    (let* ([s (compile-expr scrut env (rep-type r))]
           [scrut-binder (car (bind! 'cb r))])
      (case-of s scrut-binder ty
        (map-in-order
         (lambda (a)
           (case (car a)
             [(default) (alt-default (compile-expr (cadr a) env ty))]
             [(int) (alt-int (cadr a) (compile-expr (caddr a) env ty))]
             [(con)
              (let ([new-binders (bind-all! (caddr a))])
                (alt-con (cadr a) (map car new-binders)
                         (compile-expr (cadddr a) (append (map cdr new-binders) env) ty)))]
             [else (error 'compile-case "bad alt" a)]))
         alts))))

  ;; A top fun: name, params ((x REP) ...), result REP, body. A rec
  ;; group of one: it may call itself.
  (define (deftop! name params res body)
    (set! serial 0)
    (let* ([new-binders (bind-all! params)]
           [ty (apply arrs (append (map (lambda (p) (rep-type (cadr p))) params)
                                   (list (rep-type res))))])
      (top-rec (me name) ty
        (lam (map car new-binders)
             (compile-expr body (map cdr new-binders) (rep-type res)))))))
