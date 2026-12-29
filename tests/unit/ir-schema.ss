;;; The Lower IR schema (vhc/chr/ir.chr, spec §7.3): its types and
;;; constructors, the generated library under a prefix, a fasl round trip.
(import (chezscheme) (tests harness)
        (only (tests unit-util) ir-schema-path)
        (only (checker schema) read-schema schema->sigs)
        (prefix (ychr ground-types ir) ir:)
        (prefix (ychr ground-types core) core:))

;;; The schema: its types, constructors and fields.

(define schema
  (call-with-input-file ir-schema-path read))

;; The (type ...) entries.
(define types
  (filter (lambda (x) (and (pair? x) (eq? (car x) 'type))) (cddr schema)))

;; The (constructor ...) entries of a type: after NAME, PARAMS and its
;; (scheme T-type?).
(define (type-constructors t)
  (filter (lambda (x) (and (pair? x) (eq? (car x) 'constructor))) (cdddr t)))

;; Every (constructor NAME FUNCTOR (scheme ...) FIELD...), in file order.
(define constructors
  (fold-right (lambda (t acc) (append (type-constructors t) acc)) '() types))

;; The fields of constructor entry k, (field LABEL TYPE) each, without
;; their (scheme ...).
(define (entry-fields k)
  (map (lambda (f) (list (car f) (cadr f) (caddr f))) (cddddr k)))

;; The constructor named c. Not constructor: (chezscheme) exports it,
;; a record clause.
(define (constructor-named c)
  (find (lambda (k) (eq? (cadr k) c)) constructors))

(check-equal! "ir header"
              '(ychr-schema 2 (module ir) (library (ychr ground-types ir)))
              (list (car schema) (cadr schema) (caddr schema) (cadddr schema)))

;; One entry per production of §7.3, in file order.
(check-equal! "ir types and constructors"
              '((var var)
                (atom use lit str void)
                (rhs fun thunk con pap string)
                (effect no_effect can_fail throws_exception read_write_effect)
                (op primop foreign)
                (expr atom call apply prim let letrec eval case join joinrec jump
                      values let-values)
                (bind bind)
                (jbind jbind)
                (alt alt)
                (top top)
                (capi_entry capi_entry)
                (ctype c_rep c_bool)
                (fexport_entry fexport_entry)
                (module module))
              (map (lambda (t) (cons (cadr t) (map cadr (type-constructors t)))) types))

;; Every constructor with its fields, (LABEL KIND) each, in order. Own
;; types are ir:, Core's are core:.
(define constructor-table
  '((var (name core:name) (rep core:rep) (evaluated bool))
    (use (var ir:var))
    (lit (lit core:literal))
    (str (index int))
    (void)
    (fun (params (list ir:var)) (body ir:expr) (known_calls bool))
    (thunk (body ir:expr))
    (con (con core:name) (args (list ir:atom)))
    (pap (fn ir:var) (args (list ir:atom)))
    (string (index int))
    (no_effect)
    (can_fail)
    (throws_exception)
    (read_write_effect)
    (primop (name string))
    (foreign (conv core:conv) (safety core:safety) (target core:target)
             (args (list core:rep)) (res core:rep))
    (atom (atom ir:atom))
    (call (fn ir:var) (args (list ir:atom)))
    (apply (fn ir:var) (args (list ir:atom)))
    (prim (op ir:op) (args (list ir:atom)) (effect ir:effect) (out_of_line bool))
    (let (bndr ir:var) (rhs ir:rhs) (body ir:expr))
    (letrec (binds (list ir:bind)) (body ir:expr))
    (eval (bndr ir:var) (rhs ir:expr) (body ir:expr))
    (case (scrut ir:atom) (alts (list ir:alt)))
    (join (label core:name) (params (list ir:var)) (rhs ir:expr) (body ir:expr))
    (joinrec (joins (list ir:jbind)) (body ir:expr))
    (jump (label core:name) (args (list ir:atom)))
    (values (atoms (list ir:atom)))
    (let-values (bndrs (list ir:var)) (rhs ir:expr) (body ir:expr))
    (bind (bndr ir:var) (rhs ir:rhs))
    (jbind (label core:name) (params (list ir:var)) (rhs ir:expr))
    (alt (con core:altcon) (bndrs (list ir:var)) (rhs ir:expr))
    (top (bndr ir:var) (rhs ir:rhs))
    (capi_entry (label string) (header (scheme:opt string)) (isfun bool)
                (args (list core:rep)) (res (scheme:opt core:rep)))
    (c_rep (rep core:rep))
    (c_bool)
    (fexport_entry (cname string) (args (list ir:ctype)) (res (scheme:opt ir:ctype))
                   (io bool) (bndr ir:var))
    (module (unit string) (module string) (level int) (exports (list core:export))
            (decls (list core:decl)) (binds (list ir:top))
            (strings (list scheme:bytevector)) (capis (list ir:capi_entry))
            (fexports (list ir:fexport_entry)))))

(check-equal! "constructors and their fields" constructor-table
              (map (lambda (k) (cons (cadr k) (map cdr (entry-fields k)))) constructors))

(let ([fields (apply append (map entry-fields constructors))])
  (check-equal! "fields are labelled" '() (filter (lambda (f) (not (cadr f))) fields)))

;; The quoted names keep their spelling in the library.
(check-equal! "fun entry"
              '(constructor fun ir__fun (scheme make-fun fun?))
              (list-head (constructor-named 'fun) 4))
(check-equal! "let-values entry"
              '(constructor let-values ir__let-values
                            (scheme make-let-values let-values?)
                            (field bndrs (list ir:var)
                                   (scheme let-values-bndrs let-values-with-bndrs)))
              (list-head (constructor-named 'let-values) 5))

(check-equal! "checker reads the schema" '()
              (let-values ([(facts msgs) (schema->sigs (read-schema "build/gen" 'ir))])
                msgs))

;;; The library: a module with f = \x -> x, a top-level Addr# string
;;; s, a prim that calls strlen on it, a data declaration, a capi
;;; entry and a foreign export.

(define xvar (ir:make-var (core:make-l "x" 0) core:lifted #f))
(define fvar (ir:make-var (core:make-e "main" "M" "f") core:lifted #t))
(define svar (ir:make-var (core:make-e "main" "M" "s") core:addr #t))
(define nvar (ir:make-var (core:make-e "main" "M" "n") core:lifted #f))
(define strlen
  (ir:make-foreign core:ccall core:unsafe (core:make-static "strlen" #t)
                   (list core:addr) core:word))
(define tname (core:make-e "main" "M" "T"))
(define m
  (ir:make-module
   "main" "M" 1 (list (core:make-export core:nsvar (ir:var-name fvar)))
   (list (core:make-data tname '() (core:make-tv tname) '()))
   (list (ir:make-top fvar
                      (ir:make-fun (list xvar) (ir:make-atom (ir:make-use xvar)) #f))
         (ir:make-top svar (ir:make-string 0))
         (ir:make-top nvar
                      (ir:make-thunk
                       (ir:make-prim strlen (list (ir:make-use svar) ir:void)
                                     ir:read_write_effect #t))))
   (list #vu8(104 105 0))
   (list (ir:make-capi_entry "S_ISDIR" "sys/stat.h" #t (list core:word32) core:int32))
   (list (ir:make-fexport_entry "foo" (list (ir:make-c_rep core:int32) ir:c_bool) #f #t
                                nvar))))

(check! "module-type?" (ir:module-type? m))
(check! "var-rep is Core's lifted" (core:lifted? (ir:var-rep xvar)))
(check! "effect-type?" (ir:effect-type? ir:can_fail))
(check! "can_fail is not a Core atom"
        (not (or (core:rep-type? ir:can_fail) (core:altcon-type? ir:can_fail)
                 (core:safety-type? ir:can_fail))))
(check! "void is an atom" (and (ir:atom-type? ir:void) (ir:void? ir:void)))
(check! "let-values?"
        (ir:let-values?
         (ir:make-let-values (list xvar) (ir:make-values '())
                             (ir:make-atom (ir:make-use xvar)))))

;;; fasl round trip in memory (§12 req. 6). Records compare by eq?, so
;;; check through accessors.

(define (fasl-copy x)
  (let-values ([(port get) (open-bytevector-output-port)])
    (fasl-write x port)
    (fasl-read (open-bytevector-input-port (get)))))

(let* ([m2 (fasl-copy m)]
       [tops (ir:module-binds m2)]
       [rhs (ir:top-rhs (car tops))]
       [srhs (ir:top-rhs (cadr tops))]
       [p (ir:thunk-body (ir:top-rhs (caddr tops)))]
       [op (ir:prim-op p)])
  (check! "fasl module?" (ir:module? m2))
  (check-equal! "fasl module-unit" "main" (ir:module-unit m2))
  (check! "fasl export ns" (core:nsvar? (core:export-ns (car (ir:module-exports m2)))))
  (check! "fasl fun?" (ir:fun? rhs))
  (check! "fasl var rep" (core:lifted? (ir:var-rep (car (ir:fun-params rhs)))))
  (check-equal! "fasl l-occ" "x"
                (core:l-occ (ir:var-name (ir:use-var (ir:atom-atom (ir:fun-body rhs))))))
  (check-equal! "fasl strings" '(#vu8(104 105 0)) (ir:module-strings m2))
  (let ([c (car (ir:module-capis m2))])
    (check-equal! "fasl capi label" "S_ISDIR" (ir:capi_entry-label c))
    (check-equal! "fasl capi header" "sys/stat.h" (ir:capi_entry-header c))
    (check! "fasl capi args" (core:word32? (car (ir:capi_entry-args c))))
    (check! "fasl capi res" (core:int32? (ir:capi_entry-res c))))
  (let* ([x (car (ir:module-fexports m2))]
         [args (ir:fexport_entry-args x)])
    (check-equal! "fasl fexport cname" "foo" (ir:fexport_entry-cname x))
    (check! "fasl fexport c_rep" (core:int32? (ir:c_rep-rep (car args))))
    (check! "fasl fexport c_bool" (ir:c_bool? (cadr args)))
    (check-equal! "fasl fexport res" #f (ir:fexport_entry-res x))
    (check-equal! "fasl fexport io" #t (ir:fexport_entry-io x))
    (check-equal! "fasl fexport bndr" "n"
                  (core:e-occ (ir:var-name (ir:fexport_entry-bndr x)))))
  (check-equal! "fasl string rhs" 0 (and (ir:string? srhs) (ir:string-index srhs)))
  (check! "fasl foreign" (and (ir:foreign? op) (core:ccall? (ir:foreign-conv op))
                              (core:word? (ir:foreign-res op))))
  (check-equal! "fasl foreign target" "strlen"
                (core:static-label (ir:foreign-target op)))
  (check! "fasl void" (ir:void? (cadr (ir:prim-args p))))
  (check! "fasl read_write_effect" (ir:read_write_effect? (ir:prim-effect p)))
  (check! "fasl nullary atom" (ir:can_fail? (fasl-copy ir:can_fail)))
  (check! "fasl data decl" (core:data? (car (ir:module-decls m2))))
  (check-equal! "fasl data name" "T"
                (core:e-occ (core:data-name (car (ir:module-decls m2))))))

(check-equal! "fasl str" 0 (ir:str-index (fasl-copy (ir:make-str 0))))
