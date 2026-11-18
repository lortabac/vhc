;;; The externals section of every Core golden (spec 6.1, Externals;
;;; D167): a small Lint 1 scoping run. Every name that needs a
;;; declaration or an extid has one, inside the extids and extdecls
;;; too, and nothing more is there. The files are read with read and
;;; walked as plain s-expressions.
(import (chezscheme) (tests harness) (tests unit-util) (tests core-util))

;; Is x an e name, (e UNIT MODULE OCC)?
(define (e-name? x)
  (and (pair? x) (eq? (car x) 'e)))

;; The (UNIT MODULE) of an e name.
(define (name-module name)
  (list (cadr name) (caddr name)))

;; (UNIT MODULE OCC) of an e name, for the sort check.
(define (name-key name)
  (list (cadr name) (caddr name) (cadddr name)))

;; Is key a strictly before key b, by code point?
(define (key<? a b)
  (cond
    [(null? a) #f]
    [(string<? (car a) (car b)) #t]
    [(string=? (car a) (car b)) (key<? (cdr a) (cdr b))]
    [else #f]))

;; Are the keys strictly ascending?
(define (ascending? keys)
  (or (null? keys) (null? (cdr keys))
      (and (key<? (car keys) (cadr keys)) (ascending? (cdr keys)))))

;; A set of names: an equal? hashtable. Used for lookups only.
(define (make-name-set) (make-hashtable equal-hash equal?))

;; Adds name to set.
(define (set-add! set name) (hashtable-set! set name #t))

;; Is name in set?
(define (set-has? set name) (hashtable-contains? set name))

;; The DECL heads. abstract has no CONs and occurs only in extdecls.
(define decl-heads '(data newtype class family prim abstract axiom))

;; The heads of the entries that are not bindings, rules, specs or
;; foreign entries.
(define entry-heads (append '(extid extdecl) decl-heads))

;; The CONs of a declaration.
(define (decl-cons d)
  (case (car d)
    [(data) (list-ref d 4)]
    [(newtype) (list (list-ref d 4))]
    [(class) (list (list-ref d 5))]
    [else '()]))

;; The result type of a TYPE: under its foralls and arrows.
(define (result-type t)
  (cond
    [(and (pair? t) (eq? (car t) 'forall)) (result-type (cadddr t))]
    [(and (pair? t) (eq? (car t) 'arrow)) (result-type (list-ref t 4))]
    [else t]))

;; Calls f on every list in x whose head is a symbol, x itself too.
(define (walk f x)
  (when (pair? x)
    (when (symbol? (car x)) (f x))
    (for-each (lambda (y) (walk f y)) (if (list? x) x '()))))

;; What one file says, gathered once.
(define-record-type file-info
  (fields path module extids extdecls decls others
          ;; con name -> the NAME of the declaration that holds it
          holders
          ;; the NAMEs of the prim declarations
          prims)
  (sealed #t))

;; Reads a golden.
(define (read-info path)
  (let* ([ds (read-all path)]
         [header (cadr ds)]
         [entries (cddr ds)]
         [of-head (lambda (h) (filter (lambda (d) (eq? (car d) h)) entries))]
         [extdecls (map cadr (of-head 'extdecl))]
         [decls (filter (lambda (d) (memq (car d) decl-heads)) entries)]
         [holders (make-name-set)]
         [prims (make-name-set)])
    (for-each
     (lambda (d)
       (when (eq? (car d) 'prim) (set-add! prims (cadr d)))
       (for-each (lambda (c) (hashtable-set! holders (cadr c) (cadr d)))
                 (decl-cons d)))
     (append decls extdecls))
    (make-file-info path (list (cadr header) (caddr header))
                    (of-head 'extid) extdecls decls
                    (filter (lambda (d) (not (memq (car d) entry-heads))) entries)
                    holders prims)))

;; The declaration NAMEs that x names: tcon, the holder of a tprom,
;; acon or dfun constructor, an axiom's tycon, a newtype's AXIOM. An
;; acon of an unboxed constructor names its worker's result prim. A
;; constructor with neither gives its own name, which no declaration
;; has, so the check below reports it.
(define (named-decls info x)
  (let ([acc '()])
    (define (add! n) (when (e-name? n) (set! acc (cons n acc))))
    (define (holder! con)
      (let ([h (hashtable-ref (file-info-holders info) con #f)]
            [u (unboxed-tycon info con)])
        (cond
          [h (add! h)]
          [u (add! u)]
          [else (add! con)])))
    (walk (lambda (form)
            (case (car form)
              [(tcon) (add! (cadr form))]
              [(tprom acon) (holder! (cadr form))]
              [(dfun) (holder! (caddr form))]
              [(axiom) (add! (cadddr form))]
              [(newtype) (add! (list-ref form 5))]
              [else (void)]))
          x)
    acc))

;; The extid of name, or #f.
(define (extid-of info name)
  (find (lambda (x) (equal? (cadr x) name)) (file-info-extids info)))

;; The prim tycon an unboxed worker con builds: its extid's result, or
;; #f when it has no worker extid or the result is no prim.
(define (unboxed-tycon info con)
  (let ([x (extid-of info con)])
    (and x (eq? (list-ref x 4) 'worker)
         (let ([r (result-type (caddr x))])
           (and (pair? r) (eq? (car r) 'tcon)
                (set-has? (file-info-prims info) (cadr r))
                (cadr r))))))

;; Every (var e-name) in x.
(define (vars-in x)
  (let ([acc '()])
    (walk (lambda (form)
            (when (and (eq? (car form) 'var) (e-name? (cadr form)))
              (set! acc (cons (cadr form) acc))))
          x)
    acc))

;; Every acon name in x.
(define (acons-in x)
  (let ([acc '()])
    (walk (lambda (form)
            (when (eq? (car form) 'acon) (set! acc (cons (cadr form) acc))))
          x)
    acc))

;; The top-level binders and spec NAMEs of the file.
(define (top-binders info)
  (let ([set (make-name-set)])
    (for-each
     (lambda (d)
       (case (car d)
         [(nonrec) (set-add! set (cadr (cadr d)))]
         [(rec) (for-each (lambda (def) (set-add! set (cadr (cadr def)))) (cdr d))]
         [(spec) (set-add! set (list-ref d 5))]
         [else (void)]))
     (file-info-others info))
    set))

;; The WORKERs of the module's own constructors.
(define (own-workers info)
  (let ([set (make-name-set)])
    (for-each (lambda (d)
                (for-each (lambda (c) (set-add! set (list-ref c 7))) (decl-cons d)))
              (file-info-decls info))
    set))

;; Is the extid an unboxed worker (its con builds a prim)?
(define (unboxed-worker? info x)
  (and (not (hashtable-ref (file-info-holders info) (cadr x) #f))
       (unboxed-tycon info (cadr x))
       #t))

;; The extdecls reached from the module's entries and extids, closed
;; under naming, as a set. A closed family's axiom is reached through
;; its family, one axiom per family at most. The file can't say if a
;; family is closed, so an open family's instance axiom would pass
;; here if it were alone.
(define (reached info)
  (let ([seen (make-name-set)]
        [by-name (make-name-set)]
        [with-axiom (make-name-set)])
    (for-each (lambda (d) (hashtable-set! by-name (cadr d) d))
              (file-info-extdecls info))
    (let loop ([todo (apply append
                            (map (lambda (x) (named-decls info x))
                                 (append (file-info-decls info)
                                         (file-info-others info)
                                         (file-info-extids info))))])
      (unless (null? todo)
        (let ([n (car todo)])
          (if (or (set-has? seen n) (not (hashtable-ref by-name n #f)))
              (loop (cdr todo))
              (begin
                (set-add! seen n)
                (loop (append (named-decls info (hashtable-ref by-name n #f))
                              (cdr todo))))))))
    (for-each (lambda (d)
                (when (and (eq? (car d) 'axiom)
                           (set-has? seen (cadddr d))
                           (not (set-has? with-axiom (cadddr d)))
                           (let ([f (hashtable-ref by-name (cadddr d) #f)])
                             (and f (eq? (car f) 'family))))
                  (set-add! with-axiom (cadddr d))
                  (set-add! seen (cadr d))))
              (file-info-extdecls info))
    seen))

;; The checks of one golden.
(define (check-file! info)
  (let* ([path (file-info-path info)]
         [own? (lambda (n) (equal? (name-module n) (file-info-module info)))]
         [what (lambda (s) (string-append path ": " s))]
         [all (append (file-info-decls info) (file-info-extids info)
                      (file-info-extdecls info) (file-info-others info))]
         [declared (make-name-set)]
         [binders (top-binders info)]
         [workers (own-workers info)]
         [vars (apply append (map vars-in (file-info-others info)))]
         [acons (apply append (map acons-in all))]
         [seen (reached info)]
         [holder? (lambda (con) (and (hashtable-ref (file-info-holders info) con #f) #t))]
         [var-ok? (lambda (n)
                    (let ([x (extid-of info n)])
                      (or (set-has? binders n)
                          (and (own? n) (set-has? workers n))
                          (and x (or (not (own? n)) (unboxed-worker? info x))))))])
    (for-each (lambda (d) (set-add! declared (cadr d)))
              (append (file-info-decls info) (file-info-extdecls info)))
    (check-equal! (what "every var has a binder, a worker or an extid") '()
                  (filter (lambda (n) (not (var-ok? n))) vars))
    (check-equal! (what "every named declaration is declared") '()
                  (filter (lambda (n) (not (set-has? declared n)))
                          (apply append (map (lambda (x) (named-decls info x)) all))))
    (check-equal! (what "every worker extid's con has a declaration") '()
                  (map cadr
                       (filter (lambda (x)
                                 (and (eq? (list-ref x 4) 'worker)
                                      (not (holder? (cadr x)))
                                      (not (unboxed-tycon info (cadr x)))))
                               (file-info-extids info))))
    (check-equal! (what "every acon has a CON or an unboxed worker extid") '()
                  (filter (lambda (n) (not (or (holder? n) (unboxed-tycon info n))))
                          acons))
    (check-equal! (what "every extid is a var or an unboxed acon") '()
                  (map cadr
                       (filter (lambda (x)
                                 (not (or (member (cadr x) vars)
                                          (and (unboxed-worker? info x)
                                               (member (cadr x) acons)))))
                               (file-info-extids info))))
    (check-equal! (what "every extdecl is reached") '()
                  (filter (lambda (n) (not (set-has? seen n)))
                          (map cadr (file-info-extdecls info))))
    (check-equal! (what "no extid or extdecl of this module, but unboxed workers") '()
                  (append
                   (map cadr
                        (filter (lambda (x)
                                  (and (own? (cadr x)) (not (unboxed-worker? info x))))
                                (file-info-extids info)))
                   (filter own? (map cadr (file-info-extdecls info)))))
    (check! (what "extids ascending")
            (ascending? (map (lambda (x) (name-key (cadr x))) (file-info-extids info))))
    (check! (what "extdecls ascending")
            (ascending? (map (lambda (d) (name-key (cadr d))) (file-info-extdecls info))))
    (check-equal! (what "every primop is of GHC.Internal.Prim") '()
                  (filter (lambda (n)
                            (not (equal? (name-module n)
                                         '("ghc-internal" "GHC.Internal.Prim"))))
                          (map cadr (filter (lambda (x) (eq? (list-ref x 4) 'primop))
                                            (file-info-extids info)))))))

(define goldens
  (map (lambda (rel) (string-append golden-dir "/" rel)) (vcore-files golden-dir)))

(define infos (map read-info goldens))

(check! "some goldens" (> (length goldens) 20))

(for-each
 (lambda (info)
   (let ([h (cadr (read-all (file-info-path info)))])
     (check-equal! (string-append (file-info-path info) ": EXTERNALS is #t") #t
                   (list-ref h 6)))
   (check-file! info))
 infos)

;; The unboxed pair tycon.
(define tuple2 '(e "ghc-internal" "GHC.Internal.Types" "Tuple2#"))

;; Across the corpus: each IDKIND, an unboxed tuple prim, a class and an
;; abstract (D170).
(let ([extids (apply append (map file-info-extids infos))]
      [extdecls (apply append (map file-info-extdecls infos))])
  (for-each
   (lambda (kind)
     (check! (string-append "the corpus has a " (symbol->string kind) " extid")
             (exists (lambda (x) (eq? (list-ref x 4) kind)) extids)))
   '(vanilla worker primop classop))
  (check! "the corpus has an unboxed tuple prim extdecl"
          (exists (lambda (d) (and (eq? (car d) 'prim) (equal? (cadr d) tuple2)))
                  extdecls))
  (check! "the corpus has a class extdecl"
          (exists (lambda (d) (eq? (car d) 'class)) extdecls))
  (check! "the corpus has an abstract extdecl"
          (exists (lambda (d) (eq? (car d) 'abstract)) extdecls)))
