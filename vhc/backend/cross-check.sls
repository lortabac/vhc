;;; The cross-check (spec §9.2, §14 item 25, D216): a module's extids
;;; and extdecls against the ifaces it is compiled against. See Note
;;; [Cross-check].
(library (vhc backend cross-check)
  (export cross-check)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc core print) print-rep)
          (only (vhc backend rep) rep=? nospec-name?)
          (only (vhc backend core-iface) decl->tycon decl-name)
          (only (vhc backend lower-env) make-type-env arity-mismatch?)
          (only (vhc backend imports) imports-binder imports-tycon imports-source
                name-text)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types iface) iface:))

  #| Note [Cross-check]

  An importer's extids and extdecls come from GHC's view of the
  other module, its .vbi from that module's own Core. They can
  differ: a stale .vbi (the module changed, the importer was not
  exported again) would give wrong code, and the boot store has real
  gaps (§14 item 25: an importer inlines GHC's optimized $dm
  unfoldings, which name binders the exported, desugared Core lacks).
  compile checks it after it reads the imports and before it lowers.
  The first problem stops the file, exit 2:

    PATH: interface mismatch with VBI: WHAT

  VBI is the .vbi's path, or "the built-in GHC.Internal.Prim". WHAT
  names the extid or decl (UNIT:MODULE.occ) and the first difference,
  "here" being the importer's view:

  - a vanilla, classop or primop extid: its binder exists, its REP is
    the binder's rep, and for fun N the TYPE can take N params (Note
    [Arity from TYPE]). A primop with no binder is skipped: a SIMD
    op, which lowering reports as a diag. So is nospec: GHC wires it
    in with no binder anywhere, and lowering drops it (Note [Magic
    ids] in (vhc backend lower)).
  - a worker extid: nothing. Its con is checked with its decl.
  - a data, newtype, class or prim extdecl: the tycon exists, and
    decl->tycon of the extdecl equals it: the dkind, the con count,
    and per con its occ, tag, fields (rep and strict mark) and repr
    class. An erased class con is a unary class. A record's uid is
    not compared: it hashes the TYPE text, and the two views may
    name a type var apart (a vs a1, same serial: TrApp in the boot
    store). Codegen takes the uid from the .vbi, so the importer's
    is never used. A field TYPE change with the same reps is not
    seen: it does not change the layout.
  - family, abstract and axiom extdecls have no facts: nothing.

  An extid or extdecl of a module that imports has no iface of (the
  module itself) is skipped.
  |#

  #| Note [Arity from TYPE]

  fun N counts params after flattening: a tuple param is one per
  leaf, a zero param (State#, and (# #), whose rep is zero) one. The TYPE counts Core
  params, so arity-mismatch? (vhc backend lower-env) sums the widths
  of the arrow params, as lowering flattens them. It is a mismatch
  only when that is certain:

  - the sums skip over N: a tuple param would straddle the end;
  - the walk stops at a data or prim tycon before N: a value of that
    type is no function.

  Else it is no error. The TYPE may hide arrows: f :: Int -> IO () is
  fun 2, IO being a newtype of a function. A type var, a family or a
  param of unknown rep give no answer either.
  |#

  ;; The problems of v against imports, extids then extdecls, in Core
  ;; order: "interface mismatch with VBI: WHAT" (Note [Cross-check]).
  (define (cross-check v imports)
    (let ([env (make-type-env v imports)])
      (append (fold-right (lambda (x acc)
                            (let ([p (check-extid env imports x)])
                              (if p (cons p acc) acc)))
                          '()
                          (cf:vcore-extids v))
              (fold-right (lambda (x acc)
                            (let ([p (check-extdecl imports (core:extdecl-decl x))])
                              (if p (cons p acc) acc)))
                          '()
                          (cf:vcore-extdecls v)))))

  ;; "interface mismatch with VBI: NAME: what", VBI the source of
  ;; name's module.
  (define (mismatch source name what)
    (string-append "interface mismatch with " source ": " (name-text name) ": " what))

  ;;; Extids

  (define (check-extid env imports x)
    (let ([name (core:extid-name x)])
      (match (core:extid-kind x)
        [(core:worker) none]
        [(core:primop)
         (let ([b (imports-binder imports name)]
               [source (imports-source imports name)])
           (if (and b source) (binder-problem env source x b) none))]
        [(core:vanilla) (check-value env imports x)]
        [(core:classop) (check-value env imports x)])))

  ;; A vanilla or classop extid x.
  (define (check-value env imports x)
    (let* ([name (core:extid-name x)]
           [source (imports-source imports name)])
      (if source
          (let ([b (imports-binder imports name)])
            (cond
              [b (binder-problem env source x b)]
              [(nospec-name? name) none]
              [else (some (mismatch source name "no binder in the interface"))]))
          none)))

  ;; The first difference between the extid x and its binder b.
  (define (binder-problem env source x b)
    (let ([name (core:extid-name x)]
          [rep (core:extid-rep x)])
      (cond
        [(not (rep=? rep (iface:binder-rep b)))
         (some (mismatch source name
                         (string-append "rep " (rep-text rep) " here, "
                                        (rep-text (iface:binder-rep b))
                                        " in the interface")))]
        [else
         (match (iface:binder-kind b)
           [(iface:fun n)
            (if (arity-mismatch? env (core:extid-type x) n)
                (some (mismatch source name
                                (string-append "fun " (number->string n) " in the"
                                               " interface does not fit its type")))
                none)]
           [(iface:caf) none]
           [(iface:static_con _) none]
           [(iface:static_pap _) none]
           [(iface:unlifted) none])])))

  (define (rep-text rep)
    (call-with-string-output-port (lambda (out) (print-rep out rep))))

  ;;; Extdecls

  ;; The problem of the decl d of an extdecl, or none.
  (define (check-extdecl imports d)
    (let ([here (decl->tycon d)])
      (if here
          (let* ([name (decl-name d)]
                 [source (imports-source imports name)])
            (if source
                (let ([there (imports-tycon imports name)])
                  (if there
                      (let ([what (tycon-diff name here there)])
                        (if what (some (string-append "interface mismatch with " source
                                                      ": " what))
                            none))
                      (some (mismatch source name "no tycon in the interface"))))
                none))
          none)))

  ;; The first difference of the tycon of name: here (the importer's)
  ;; and there (the iface's), as "NAME: what", or none.
  (define (tycon-diff name here there)
    (let ([what (lambda (s) (some (string-append (name-text name) ": " s)))]
          [hcons (iface:tycon-cons here)]
          [tcons (iface:tycon-cons there)])
      (cond
        [(not (string=? (dkind-text (iface:tycon-dkind here))
                        (dkind-text (iface:tycon-dkind there))))
         (what (string-append (dkind-text (iface:tycon-dkind here)) " here, "
                              (dkind-text (iface:tycon-dkind there))
                              " in the interface"))]
        [(not (= (length hcons) (length tcons)))
         (what (string-append "constructors: " (number->string (length hcons)) " here, "
                              (number->string (length tcons)) " in the interface"))]
        [else (cons-diff name hcons tcons)])))

  ;; The first difference of two con lists of one length.
  (define (cons-diff name hcons tcons)
    (cond
      [(null? hcons) none]
      [else
       (let ([h (car hcons)]
             [t (car tcons)])
         (if (string=? (iface:dcon-occ h) (iface:dcon-occ t))
             (or (dcon-diff (con-name name (iface:dcon-occ h)) h t)
                 (cons-diff name (cdr hcons) (cdr tcons)))
             (some (string-append (name-text name) ": constructor "
                                  (number->string (iface:dcon-tag h)) " is "
                                  (iface:dcon-occ h) " here, " (iface:dcon-occ t)
                                  " in the interface"))))]))

  ;; The name of the con occ of the type name: a con lives in its
  ;; type's module.
  (define (con-name name occ)
    (match name
      [(core:e u m _) (core:make-e u m occ)]
      [(core:l _ _) (error 'con-name "l name" name)]))

  ;; The first difference of the con name: here h, there t.
  (define (dcon-diff name h t)
    (let ([what (lambda (s) (some (string-append (name-text name) ": " s)))]
          [hf (iface:dcon-fields h)]
          [tf (iface:dcon-fields t)])
      (cond
        [(not (= (iface:dcon-tag h) (iface:dcon-tag t)))
         (what (string-append "tag " (number->string (iface:dcon-tag h)) " here, "
                              (number->string (iface:dcon-tag t)) " in the interface"))]
        [(not (= (length hf) (length tf)))
         (what (string-append "fields: " (number->string (length hf)) " here, "
                              (number->string (length tf)) " in the interface"))]
        [(fields-diff hf tf 1) => (lambda (s) (what s))]
        [(not (string=? (repr-text (iface:dcon-repr h)) (repr-text (iface:dcon-repr t))))
         (what (string-append "repr " (repr-text (iface:dcon-repr h)) " here, "
                              (repr-text (iface:dcon-repr t)) " in the interface"))]
        [else none])))

  ;; The first difference of two field lists of one length, k the
  ;; number of the first (from 1).
  (define (fields-diff hs ts k)
    (cond
      [(null? hs) none]
      [else
       (let ([h (car hs)]
             [t (car ts)]
             [field (string-append "field " (number->string k) " ")])
         (cond
           [(not (rep=? (iface:cfield-rep h) (iface:cfield-rep t)))
            (some (string-append field "rep " (rep-text (iface:cfield-rep h)) " here, "
                                 (rep-text (iface:cfield-rep t)) " in the interface"))]
           [(not (eq? (iface:cfield-strict h) (iface:cfield-strict t)))
            (some (string-append field "strict " (bool-text (iface:cfield-strict h))
                                 " here, " (bool-text (iface:cfield-strict t))
                                 " in the interface"))]
           [else (fields-diff (cdr hs) (cdr ts) (+ k 1))]))]))

  (define (bool-text b) (if b "#t" "#f"))

  (define (dkind-text k)
    (match k
      [(iface:data) "data"]
      [(iface:newtype) "newtype"]
      [(iface:class) "class"]
      [(iface:prim) "prim"]))

  ;; The repr class as text. A record's uid is left out (Note
  ;; [Cross-check]).
  (define (repr-text r)
    (match r
      [(iface:tag) "tag"]
      [(iface:record _) "record"]
      [(iface:box) "box"]
      [(iface:pair) "pair"]
      [(iface:nil) "nil"]
      [(iface:erased) "erased"])))
