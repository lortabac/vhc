;;; The Core schema (vhc/chr/core.chr, spec §6.1): its types and
;;; constructors, and the generated library under a prefix.
(import (chezscheme) (tests harness)
        (only (checker schema) read-schema schema->sigs)
        (prefix (ychr ground-types core) core:))

(define schema
  (call-with-input-file "build/gen/ychr/ground-types/core.schema.scm" read))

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

;; Its fields, (field LABEL TYPE) each.
(define (constructor-fields c) (entry-fields (constructor-named c)))

(check-equal! "core header"
              '(ychr-schema 2 (module core) (library (ychr ground-types core)))
              (list (car schema) (cadr schema) (caddr schema) (cadddr schema)))

;; The format line keeps its - in the library (YCHR #115).
(check-equal! "vhc-core entry"
              '(constructor vhc-core core__vhc-core (scheme make-vhc-core vhc-core?)
                            (field version int
                                   (scheme vhc-core-version vhc-core-with-version)))
              (constructor-named 'vhc-core))

;; One entry per production of §6.1, in file order.
(check-equal! "core types and constructors"
              '((format vhc-core)
                (header header)
                (flags flags)
                (dep dep)
                (export export)
                (ns nsvar nsdata nstc nsfield)
                (name e l)
                (rep lifted unlifted int int8 int16 int32 int64 word word8 word16
                     word32 word64 addr float double zero tuple sum)
                (bndr id tybndr cobndr)
                (info info)
                (pragma pragma)
                (inline_spec inline inlinable noinline opaque nopragma)
                (activation always never final before after)
                (rule_match conlike funlike)
                (unfolding nounf unfolding dfun)
                (unf_src srcuser srcsystem srccompulsory)
                (guidance unfwhen unfifargs unfnever)
                (ty tv tapp tcon tprom arrow forall tnum tstr tchar tcast tco)
                (fun_flag tt tc ct cc)
                (mult many one mult)
                (vis required specified inferred)
                (co co)
                (role nominal representational phantom)
                (literal num bignat char string nulladdr label)
                (fod isfunction isdata)
                (expr var lit app lam let case cast tyarg coarg fcall)
                (conv ccall capi primcall)
                (safety safe unsafe interruptible)
                (target static dynamic)
                (bind nonrec rec)
                (def def)
                (alt alt)
                (altcon acon alit default)
                (decl data newtype class family prim abstract axiom)
                (tcb tcb)
                (tcvis anon named)
                (con con)
                (reparg reparg)
                (field field)
                (srcbang srcbang)
                (unp unpnone unpack nounpack)
                (str strnone strlazy strstrict)
                (implbang lazy strict unpacked)
                (branch branch)
                (extid extid)
                (idkind vanilla worker primop classop)
                (extdecl extdecl)
                (dictsel dictsel)
                (rule rule)
                (spec spec)
                (fexport fexport)
                (fwrapper fwrapper))
              (map (lambda (t) (cons (cadr t) (map cadr (type-constructors t)))) types))

;; Every constructor with its fields, (LABEL KIND) each, in order: the
;; field order of §6.1 is the text's order.
(define constructor-table
  '((vhc-core (version int))
    (header (unit string) (module string) (flags core:flags) (deps (list core:dep))
            (exports (list core:export)) (externals bool))
    (flags (level int) (on (list string)) (off (list string)))
    (dep (unit string) (module string))
    (export (ns core:ns) (name core:name))
    (nsvar)
    (nsdata)
    (nstc)
    (nsfield)
    (e (unit string) (module string) (occ string))
    (l (occ string) (serial int))
    (lifted)
    (unlifted)
    (int)
    (int8)
    (int16)
    (int32)
    (int64)
    (word)
    (word8)
    (word16)
    (word32)
    (word64)
    (addr)
    (float)
    (double)
    (zero)
    (tuple (reps (list core:rep)))
    (sum (reps (list core:rep)))
    (id (name core:name) (type core:ty) (rep core:rep) (info (scheme:opt core:info)))
    (tybndr (name core:name) (kind core:ty))
    (cobndr (name core:name) (type core:ty))
    (info (pragma (scheme:opt core:pragma)) (unfolding core:unfolding))
    (pragma (spec core:inline_spec) (act core:activation) (sat (scheme:opt int))
            (match core:rule_match))
    (inline)
    (inlinable)
    (noinline)
    (opaque)
    (nopragma)
    (always)
    (never)
    (final)
    (before (phase int))
    (after (phase int))
    (conlike)
    (funlike)
    (nounf)
    (unfolding (src core:unf_src) (top bool) (guidance core:guidance) (expr core:expr))
    (dfun (bndrs (list core:bndr)) (con core:name) (args (list core:expr)))
    (srcuser)
    (srcsystem)
    (srccompulsory)
    (unfwhen (arity int) (unsat bool) (boring bool))
    (unfifargs (discounts (list int)) (size int) (res int))
    (unfnever)
    (tv (name core:name))
    (tapp (fn core:ty) (arg core:ty))
    (tcon (con core:name) (args (list core:ty)))
    (tprom (con core:name) (args (list core:ty)))
    (arrow (flag core:fun_flag) (mult core:mult) (arg core:ty) (res core:ty))
    (forall (bndr core:bndr) (vis core:vis) (body core:ty))
    (tnum (value int))
    (tstr (value string))
    (tchar (code int))
    (tcast (type core:ty) (co core:co))
    (tco (co core:co))
    (tt)
    (tc)
    (ct)
    (cc)
    (many)
    (one)
    (mult (type core:ty))
    (required)
    (specified)
    (inferred)
    (co (role core:role) (left core:ty) (right core:ty))
    (nominal)
    (representational)
    (phantom)
    (num (rep core:rep) (value scheme:number))
    (bignat (value int))
    (char (code int))
    (string (bytes scheme:bytevector))
    (nulladdr)
    (label (name string) (fod core:fod))
    (isfunction)
    (isdata)
    (var (name core:name))
    (lit (lit core:literal))
    (app (fn core:expr) (args (list core:expr)))
    (lam (bndrs (list core:bndr)) (body core:expr))
    (let (bind core:bind) (body core:expr))
    (case (scrut core:expr) (bndr core:bndr) (type core:ty) (alts (list core:alt)))
    (cast (expr core:expr) (co core:co))
    (tyarg (type core:ty))
    (coarg (co core:co))
    (fcall (conv core:conv) (safety core:safety) (target core:target)
           (header (scheme:opt string)) (type core:ty))
    (ccall)
    (capi)
    (primcall)
    (safe)
    (unsafe)
    (interruptible)
    (static (label string) (isfun bool))
    (dynamic)
    (nonrec (bndr core:bndr) (rhs core:expr))
    (rec (defs (list core:def)))
    (def (bndr core:bndr) (rhs core:expr))
    (alt (con core:altcon) (bndrs (list core:bndr)) (rhs core:expr))
    (acon (con core:name))
    (alit (lit core:literal))
    (default)
    (data (name core:name) (tcbs (list core:tcb)) (kind core:ty)
          (cons (list core:con)))
    (newtype (name core:name) (tcbs (list core:tcb)) (kind core:ty) (con core:con)
             (axiom core:name))
    (class (name core:name) (tcbs (list core:tcb)) (kind core:ty) (nsc int)
           (con core:con) (unary bool))
    (family (name core:name) (tcbs (list core:tcb)) (kind core:ty))
    (prim (name core:name) (tcbs (list core:tcb)) (kind core:ty))
    (abstract (name core:name) (tcbs (list core:tcb)) (kind core:ty))
    (axiom (name core:name) (role core:role) (tycon core:name)
           (branches (list core:branch)))
    (tcb (bndr core:bndr) (vis core:tcvis))
    (anon)
    (named (vis core:vis))
    (con (name core:name) (tag int) (ex (list core:bndr)) (theta (list core:ty))
         (fields (list core:field)) (res core:ty) (worker core:name)
         (repargs (list core:reparg)) (wrapper (scheme:opt core:name)))
    (reparg (type core:ty) (rep core:rep) (strict bool))
    (field (mult core:mult) (type core:ty) (rep core:rep) (srcbang core:srcbang)
           (implbang core:implbang) (label (scheme:opt string)))
    (srcbang (unp core:unp) (str core:str))
    (unpnone)
    (unpack)
    (nounpack)
    (strnone)
    (strlazy)
    (strstrict)
    (lazy)
    (strict)
    (unpacked)
    (branch (tvs (list core:bndr)) (eta_tvs (list core:bndr)) (cvs (list core:bndr))
            (lhs (list core:ty)) (rhs core:ty) (incomps (list int)))
    (extid (name core:name) (type core:ty) (rep core:rep) (kind core:idkind))
    (vanilla)
    (worker)
    (primop)
    (classop)
    (extdecl (decl core:decl))
    (dictsel (name core:name) (cls core:name) (index int))
    (rule (name string) (act core:activation) (head core:name)
          (bndrs (list core:bndr)) (args (list core:expr)) (rhs core:expr) (auto bool)
          (orphan bool))
    (spec (head core:name) (bndrs (list core:bndr)) (call core:expr)
          (pragma (scheme:opt core:pragma)) (name core:name))
    (fexport (name core:name) (type core:ty) (cname string) (conv core:conv))
    (fwrapper (label string) (type core:ty) (conv core:conv))))

(check-equal! "constructors and their fields" constructor-table
              (map (lambda (k) (cons (cadr k) (map cdr (entry-fields k)))) constructors))

(let ([fields (apply append (map entry-fields constructors))])
  (check-equal! "fields are labelled" '() (filter (lambda (f) (not (cadr f))) fields)))

;;; Variadic tails (§6.1): the constructors whose last field, a list, is
;;; spliced into the text. S02's reader and printer need the same list.

(define spliced '(tuple sum tcon tprom app rec))

(define (read-utf8 path)
  (call-with-port (open-file-input-port path (file-options) (buffer-mode block)
                                        (make-transcoder (utf-8-codec)))
    get-string-all))

;; The index of sub in str at or after start, or #f.
(define (string-search str sub start)
  (let ([n (string-length str)] [m (string-length sub)])
    (let loop ([i start])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring str i (+ i m)) sub) i]
        [else (loop (+ i 1))]))))

(define section-6.1
  (let* ([s (read-utf8 "docs/spec.md")]
         [a (string-search s "### 6.1 Core format" 0)]
         [b (string-search s "\n## 7. Backend" a)])
    (substring s a b)))

;; The items of str split on spaces outside parens.
(define (top-items str)
  (let loop ([i 0] [start 0] [depth 0] [acc '()])
    (cond
      [(= i (string-length str))
       (reverse (if (< start i) (cons (substring str start i) acc) acc))]
      [else
       (let ([c (string-ref str i)])
         (cond
           [(char=? c #\() (loop (+ i 1) start (+ depth 1) acc)]
           [(char=? c #\)) (loop (+ i 1) start (- depth 1) acc)]
           [(and (char=? c #\space) (= depth 0))
            (loop (+ i 1) (+ i 1) depth
                  (if (< start i) (cons (substring str start i) acc) acc))]
           [else (loop (+ i 1) start depth acc)]))])))

(define (all-chars? ok? str)
  (and (> (string-length str) 0) (for-all ok? (string->list str))))

(define (head-word? str)
  (and (char-lower-case? (string-ref str 0))
       (all-chars? (lambda (c) (or (char-lower-case? c) (char-numeric? c)
                                   (char=? c #\_)))
                   str)))

(define (meta-item? str)
  (or (char=? (string-ref str 0) #\()
      (all-chars? char-upper-case? str)))

;; The form (HEAD ITEM ... X …) that ends with the " …" at j in str: its
;; HEAD as a symbol, or #f when it is not a production (HEAD a lowercase
;; word, each ITEM a metavariable or a (...) group).
(define (bare-tail-head str j)
  (and (> j 0)
       (char=? (string-ref str (- j 1)) #\space)
       (let loop ([k (- j 2)] [depth 0])
         (cond
           [(< k 0) #f]
           [(char=? (string-ref str k) #\)) (loop (- k 1) (+ depth 1))]
           [(char=? (string-ref str k) #\()
            (if (= depth 0)
                (let ([items (top-items (substring str (+ k 1) (- j 1)))])
                  (and (pair? items) (pair? (cdr items))
                       (head-word? (car items))
                       (for-all meta-item? (cdr items))
                       (string->symbol (car items))))
                (loop (- k 1) (- depth 1)))]
           [else (loop (- k 1) depth)]))))

;; The heads of every form of str that ends in " …)".
(define (bare-tail-heads str)
  (let loop ([i 0] [acc '()])
    (let ([j (string-search str "\x2026;)" i)])
      (if j
          (let ([h (bare-tail-head str j)])
            (loop (+ j 1) (if (and h (not (memq h acc))) (cons h acc) acc)))
          acc))))

(define (sort-symbols xs)
  (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b))) xs))

(check-equal! "spliced constructors are §6.1's bare tails" (sort-symbols spliced)
              (sort-symbols (bare-tail-heads section-6.1)))
(check! "a spliced constructor ends with a list field"
        (for-all (lambda (c)
                   (let ([kind (caddr (car (reverse (constructor-fields c))))])
                     (and (pair? kind) (eq? (car kind) 'list))))
                 spliced))

;; The checker types every name: scheme:bytevector is a type it knows.
(check-equal! "checker reads the schema" '()
              (let-values ([(facts msgs) (schema->sigs (read-schema "build/gen" 'core))])
                msgs))

;;; The library, imported with prefix core:. Names like string?, char?,
;;; zero? and var? would clash with (chezscheme) without it.

(let* ([x (core:make-l "x" 0)]
       [lit (core:make-lit (core:make-string #vu8(104 105)))]
       [e (core:make-app (core:make-var x) (list lit))])
  (check! "app?" (core:app? e))
  (check! "expr-type?" (core:expr-type? e))
  (check-equal! "l-occ" "x" (core:l-occ (core:var-name (core:app-fn e))))
  (check-equal! "string-bytes" #vu8(104 105)
                (core:string-bytes (core:lit-lit (car (core:app-args e)))))
  (check! "core:string? is not string?"
          (and (core:string? (core:lit-lit lit)) (not (string? (core:lit-lit lit)))))
  (check! "char?" (core:char? (core:make-char 65)))
  (check! "zero?" (and (core:zero? core:zero) (not (core:zero? core:int))))
  (check! "int and float" (and (core:int? core:int) (core:float? core:float)))
  (let* ([con (core:make-con x 1 '() '() '() (core:make-tv x) x '() #f)]
         [cls (core:make-class x '() (core:make-tv x) 0 con #t)])
    (check! "class?" (core:class? cls)))
  (check-equal! "vhc-core-version" 1 (core:vhc-core-version (core:make-vhc-core 1)))
  (check! "vhc-core?" (core:vhc-core? (core:make-vhc-core 1)))
  (check! "default" (core:default? core:default)))
