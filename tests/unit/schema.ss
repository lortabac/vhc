;;; The schemas of scheme, sx, check_diag, scope and check_schema, as the
;;; checker will read them.
(import (chezscheme) (tests harness))

(define (schema-path m)
  (format "build/gen/ychr/ground-types/~a.schema.scm" m))

;; The schema of module m, as one datum.
(define (read-schema m)
  (call-with-input-file (schema-path m) read))

;; The (type ...) entries of a schema.
(define (types s)
  (filter (lambda (x) (and (pair? x) (eq? (car x) 'type))) (cddr s)))

(define (type-names s) (map cadr (types s)))

;; (type NAME PARAMS [(scheme T-type?)] CTOR...) -> the constructors.
(define (type-ctors t)
  (filter (lambda (x) (and (pair? x) (eq? (car x) 'constructor))) (cdddr t)))

;; The (scheme T-type?) of a type, or #f.
(define (type-scheme t)
  (find (lambda (x) (and (pair? x) (eq? (car x) 'scheme))) (cdddr t)))

;; All the constructors of a schema.
(define (ctors s)
  (fold-right (lambda (t acc) (append (type-ctors t) acc)) '() (types s)))

;; (constructor NAME FUNCTOR (scheme ...) FIELD...) with name c.
(define (ctor s c)
  (find (lambda (k) (eq? (cadr k) c)) (ctors s)))

;; The (scheme MAKE PRED) of a constructor.
(define (ctor-scheme k) (cadddr k))

;; The fields of a constructor as (field LABEL TYPE), without their
;; (scheme ...).
(define (ctor-fields k)
  (map (lambda (f) (list (car f) (cadr f) (caddr f))) (field-entries k)))

(define (field-entries k) (cddddr k))

;; Each type with the names of its constructors: ((T C ...) ...).
(define (type-ctor-names s)
  (map (lambda (t) (cons (cadr t) (map cadr (type-ctors t)))) (types s)))

(define (check-header! m s)
  (check-equal! (format "~a header" m)
                (list 'ychr-schema 2 (list 'module m)
                      (list 'library (list 'ychr 'ground-types m)))
                (list (car s) (cadr s) (caddr s) (cadddr s))))

;; Constructors with an unlabelled field, (field #f TYPE).
(define (unlabelled s)
  (filter (lambda (k) (exists (lambda (f) (not (cadr f))) (ctor-fields k)))
          (ctors s)))

(define scheme-s (read-schema 'scheme))

(define sx-s (read-schema 'sx))

(define diag-s (read-schema 'check_diag))

(define scope-s (read-schema 'scope))

(check-header! 'scheme scheme-s)
(check-header! 'sx sx-s)
(check-header! 'check_diag diag-s)
(check-header! 'scope scope-s)

;;; scheme

(check-equal! "scheme types"
              '(symbol char number opt pair box vector hashtable datum void condition
                parameter textual_port binary_port annotation source_object sfd
                bytevector)
              (type-names scheme-s))
(check! "scheme types are all opaque"
        (for-all (lambda (t) (equal? (cdddr t) '(opaque))) (types scheme-s)))

;;; sx

(check-equal! "sx types and constructors"
              '((loc loc)
                (at at)
                (library library)
                (import_set i_library i_only i_except i_prefix i_rename)
                (renaming renaming)
                (origin o_primitive o_std o_match o_library o_schema)
                (top top_define top_record top_expr)
                (bind bind)
                (record_def record_def)
                (rec_field rec_field)
                (mutator immutable mutable)
                (body body)
                (formals formals)
                (rest no_rest rest)
                (ref ref_local ref_global)
                (expr e_var e_quote e_quasiquote e_call e_lambda e_case_lambda
                      e_let e_let_star e_letrec e_named_let e_let_values
                      e_let_star_values e_begin e_if e_cond e_case e_when e_unless
                      e_and e_or e_set e_assert e_guard e_parameterize e_match)
                (lambda_clause lambda_clause)
                (values_bind values_bind)
                (param_bind param_bind)
                (cond_clause c_test c_arrow)
                (case_clause case_clause)
                (else_clause no_else else_clause)
                (match_clause match_clause)
                (pat p_con p_nil p_cons p_pair p_var p_wild)
                (quoted q_symbol q_number q_string q_char q_bool q_list q_pair
                        q_vector)
                (qq qq_datum qq_unquote qq_list)
                (qq_item qq_elem qq_splice)
                (group group))
              (type-ctor-names sx-s))
(check-equal! "group fields"
              '((field tops (list (sx:at sx:top))) (field assigned (list scheme:symbol))
                (field set_locals (list sx:loc)))
              (ctor-fields (ctor sx-s 'group)))
(check-equal! "e_var fields" '((field name scheme:symbol) (field ref sx:ref))
              (ctor-fields (ctor sx-s 'e_var)))
(check-equal! "at fields" '((field loc sx:loc) (field node N))
              (ctor-fields (ctor sx-s 'at)))
(check-equal! "at names" '((scheme at-type?) (scheme make-at at?)
                           ((scheme at-loc at-with-loc) (scheme at-node at-with-node)))
              (let ([t (find (lambda (t) (eq? (cadr t) 'at)) (types sx-s))]
                    [k (ctor sx-s 'at)])
                (list (type-scheme t) (ctor-scheme k) (map cadddr (field-entries k)))))
(check-equal! "nullary names" '(scheme no_rest no_rest?)
              (ctor-scheme (ctor sx-s 'no_rest)))
(check-equal! "sx fields are labelled" '() (map cadr (unlabelled sx-s)))
(check-equal! "ref fields"
              '(((field binder sx:loc))
                ((field origin sx:origin) (field name scheme:symbol)))
              (list (ctor-fields (ctor sx-s 'ref_local))
                    (ctor-fields (ctor sx-s 'ref_global))))
(check-equal! "p_con fields"
              '((field name scheme:symbol) (field module scheme:symbol)
                (field con scheme:symbol) (field args (list (sx:at sx:pat))))
              (ctor-fields (ctor sx-s 'p_con)))
(check-equal! "o_library field" '((field name (list scheme:symbol)))
              (ctor-fields (ctor sx-s 'o_library)))

;;; check_diag

(check-equal! "check_diag types" '(severity code note diag) (type-names diag-s))
(check-equal! "diag loc field" '(field loc sx:loc)
              (find (lambda (f) (eq? (cadr f) 'loc)) (ctor-fields (ctor diag-s 'diag))))
(check-equal! "check_diag fields are labelled" '() (map cadr (unlabelled diag-s)))

;;; scope

(check-equal! "scope types and constructors"
              '((header header)
                (binding binding)
                (con con)
                (lib_kind k_chez k_rnrs k_std k_match k_ground k_trusted k_project))
              (type-ctor-names scope-s))
(check-equal! "header fields"
              '((field file string)
                (field name (sx:at (list scheme:symbol)))
                (field exports (list (sx:at scheme:symbol)))
                (field imports (list (sx:at sx:import_set)))
                (field body (list syn:syn)))
              (ctor-fields (ctor scope-s 'header)))
(check-equal! "binding origin field" '(field origin sx:origin)
              (car (ctor-fields (ctor scope-s 'binding))))
(check-equal! "scope fields are labelled" '() (map cadr (unlabelled scope-s)))

;;; check_schema

(define check-schema-s (read-schema 'check_schema))

(check-header! 'check_schema check-schema-s)
(check-equal! "check_schema types and constructors"
              '((schema schema)
                (schema_type st_opaque st_algebraic)
                (schema_ctor schema_ctor)
                (schema_field labelled unlabelled))
              (type-ctor-names check-schema-s))
(check-equal! "labelled fields"
              '((field label scheme:symbol) (field type scheme:datum)
                (field get scheme:symbol) (field set scheme:symbol))
              (ctor-fields (ctor check-schema-s 'labelled)))
(check-equal! "check_schema fields are labelled" '()
              (map cadr (unlabelled check-schema-s)))
