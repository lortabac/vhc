;;; The checker's types (checker/ty.chr): the generated library, unify
;;; and its diags, instantiate and generalize, and the printer. Runs
;;; through a session of (ychr generated checker).
(import (chezscheme) (tests harness)
        (only (ychr runtime) make-var deref deep-deref ground? var?)
        (prefix (ychr ground-types ty) ty:)
        (prefix (ychr ground-types sx) sx:)
        (prefix (ychr ground-types check_diag) diag:)
        (only (ychr generated checker) checker
              unify:unify/3 unify:unify_res/3 unify:collect/1
              checker:ty_text_of/2 checker:res_text_of/2
              checker:instantiate_to/2 checker:generalize_to/3))

;;; Helpers

(define a-loc (sx:make-loc "t.sls" 3 5))

(define num ty:t_number)
(define str ty:t_string)
(define sym ty:t_symbol)

(define (t-list t) (ty:make-t_list t))
(define (t-pair a b) (ty:make-t_pair a b))
(define (one t) (ty:make-one t))
(define (many ts) (ty:make-many ts))

;; A fixed-arity function returning one value.
(define (fun args res) (ty:make-t_fun args ty:t_no_rest (one res)))

;; A function with a rest of type rest.
(define (fun* args rest res)
  (ty:make-t_fun args (ty:make-t_rest rest) (one res)))

(define (t-opaque name) (ty:make-t_opaque 'scheme name))

(define (unbound? v) (var? (deref v)))

(define (unify! s exp act) (unify:unify/3 s exp act a-loc))

(define (unify-res! s exp act) (unify:unify_res/3 s exp act a-loc))

;; Every diag so far. Empties the store.
(define (diags! s)
  (let ([out (make-var s)])
    (unify:collect/1 s out)
    (deep-deref out)))

(define (msg d) (diag:diag-message d))

(define (code d) (diag:diag-code d))

;; The one diag of s; #f if there isn't exactly one.
(define (one-diag! s)
  (let ([ds (diags! s)])
    (and (= (length ds) 1) (car ds))))

;; text, res-text, inst and gen tell an entry point and read back its
;; result.
(define (text s t)
  (let ([out (make-var s)])
    (checker:ty_text_of/2 s t out)
    (deep-deref out)))

(define (res-text s r)
  (let ([out (make-var s)])
    (checker:res_text_of/2 s r out)
    (deep-deref out)))

(define (inst s scheme)
  (let ([out (make-var s)])
    (checker:instantiate_to/2 s scheme out)
    (deep-deref out)))

(define (gen s t vs)
  (let ([out (make-var s)])
    (checker:generalize_to/3 s t vs out)
    (deep-deref out)))

;; Text of t in a fresh session.
(define (text1 t) (text (checker) t))

;; Checks that t is a C (pred) and is ground.
(define (check-term! name pred t)
  (check! (string-append name "?") (pred t))
  (check! (string-append name " ground?") (ground? t)))

;;; Ground-types round trip

(check-term! "t_number" ty:t_number? ty:t_number)
(check-term! "t_condition" ty:t_condition? ty:t_condition)

(let ([t (ty:make-t_hashtable sym (t-list num))])
  (check-term! "t_hashtable" ty:t_hashtable? t)
  (check-equal! "t_hashtable-key" sym (ty:t_hashtable-key t))
  (check! "t_hashtable-value" (ty:t_list? (ty:t_hashtable-value t))))

(let ([t (fun* (list str) num ty:t_void)])
  (check-term! "t_fun" ty:t_fun? t)
  (check-equal! "t_fun-args" (list str) (ty:t_fun-args t))
  (check-equal! "t_rest-elem" num (ty:t_rest-elem (ty:t_fun-rest t)))
  (check-equal! "one-type" ty:t_void (ty:one-type (ty:t_fun-res t))))

(let ([t (ty:make-t_con 'shapes 'tree (list num))])
  (check-term! "t_con" ty:t_con? t)
  (check-equal! "t_con-module" 'shapes (ty:t_con-module t))
  (check-equal! "t_con-name" 'tree (ty:t_con-name t))
  (check-equal! "t_con-args" (list num) (ty:t_con-args t)))

(check-equal! "t_opaque fields" '(scheme sfd)
              (let ([t (t-opaque 'sfd)])
                (list (ty:t_opaque-module t) (ty:t_opaque-name t))))

(let ([t (ty:make-t_rec '(a b) 'job)])
  (check-term! "t_rec" ty:t_rec? t)
  (check-equal! "t_rec-lib" '(a b) (ty:t_rec-lib t))
  (check-equal! "t_rec-name" 'job (ty:t_rec-name t)))

(check-equal! "t_gen-index" 2 (ty:t_gen-index (ty:make-t_gen 2)))
(check-equal! "many-types" (list num str) (ty:many-types (many (list num str))))

(let* ([sig (ty:make-iface_sig 'f (list (fun (list num) num)) "number → number")]
       [rec (ty:make-iface_rec 'job (list (ty:make-iface_field 'id num)) "(id : number)")]
       [iface (ty:make-iface '(a b) (list sig) (list rec))])
  (check-term! "iface" ty:iface? iface)
  (check-equal! "iface-lib" '(a b) (ty:iface-lib iface))
  (check-equal! "iface_sig-name" 'f (ty:iface_sig-name sig))
  (check-equal! "iface_sig-text" "number → number" (ty:iface_sig-text sig))
  (check-equal! "iface_rec-name" 'job (ty:iface_rec-name rec))
  (check-equal! "iface_rec-text" "(id : number)" (ty:iface_rec-text rec))
  (check-equal! "iface_field-type" num
                (ty:iface_field-type (car (ty:iface_rec-fields rec)))))

;;; Unify

(let ([s (checker)])
  (unify! s num num)
  (check-equal! "number/number: no diag" '() (diags! s)))

(let* ([s (checker)]
       [_ (unify! s num str)]
       [d (one-diag! s)])
  (check! "number/string: one diag" (diag:diag? d))
  (check! "code type_mismatch" (diag:type_mismatch? (code d)))
  (check-equal! "number/string: message"
                "this expression has type string, but number was expected"
                (msg d)))

(let* ([s (checker)] [a (make-var s)])
  (unify! s a num)
  (check-equal! "var/number binds" num (deep-deref a))
  (check-equal! "var/number: no diag" '() (diags! s)))

(let* ([s (checker)] [a (make-var s)])
  (unify! s num a)
  (check-equal! "number/var binds" num (deep-deref a)))

(let* ([s (checker)] [a (make-var s)] [b (make-var s)])
  (unify! s a b)
  (unify! s b num)
  (check-equal! "var/var then number: a" num (deep-deref a))
  (check-equal! "var/var then number: b" num (deep-deref b)))

(let* ([s (checker)] [a (make-var s)])
  (unify! s (t-list a) (t-list num))
  (check-equal! "list(α)/list(number)" num (deep-deref a)))

(let* ([s (checker)]
       [_ (unify! s (t-list num) (t-list str))]
       [d (one-diag! s)])
  (check-equal! "nested mismatch shows whole types"
                "this expression has type list(string), but list(number) was expected"
                (and d (msg d))))

(let* ([s (checker)] [a (make-var s)])
  (unify! s (t-pair a str) (t-pair num num))
  (check! "pair mismatch: one diag" (diag:diag? (one-diag! s)))
  (check! "α still unbound (sides unchanged)" (unbound? a)))

(let* ([s (checker)] [a (make-var s)])
  (unify! s a (t-list a))
  (let ([d (one-diag! s)])
    (check! "occurs: infinite_type" (and d (diag:infinite_type? (code d))))
    (check-equal! "occurs: message" "infinite type: α = list(α)" (and d (msg d))))
  (check! "α unbound after" (unbound? a)))

(let* ([s (checker)] [a (make-var s)] [b (make-var s)])
  (unify! s (fun (list a) b) (fun (list b) (t-list a)))
  (let ([d (one-diag! s)])
    (check! "occurs via fun: infinite_type"
            (and d (diag:infinite_type? (code d))))
    ;; Both types are named together: α and β mean the same on both
    ;; sides of the message.
    (check-equal! "message names vars once"
                  "infinite type: α → list(β) does not fit β → α"
                  (and d (msg d))))
  (check! "both unbound after" (and (unbound? a) (unbound? b))))

(let* ([s (checker)] [a (make-var s)] [b (make-var s)])
  (unify! s (fun (list a) str) (fun (list num) b))
  (check-equal! "fun same arity: arg" num (deep-deref a))
  (check-equal! "fun same arity: result" str (deep-deref b))
  (check-equal! "fun same arity: no diag" '() (diags! s)))

(let* ([s (checker)] [a (make-var s)])
  (unify! s (fun (list a) num) (fun (list num num) num))
  (let ([d (one-diag! s)])
    (check! "arity: arg_count" (and d (diag:arg_count? (code d))))
    (check-equal! "arity: message" "wrong number of arguments: expected 1, got 2"
                  (and d (msg d))))
  (check! "nothing bound" (unbound? a)))

(let* ([s (checker)] [a (make-var s)])
  (unify! s (fun* (list a) num num) (fun (list num num) num))
  (let ([d (one-diag! s)])
    (check! "rest vs fixed: type_mismatch, not arg_count"
            (and d (diag:type_mismatch? (code d))))))

(let ([s (checker)])
  (unify! s (fun* '() num num) (fun* '() num num))
  (check-equal! "two rest functions: no diag" '() (diags! s)))

(let ([s (checker)])
  (unify! s (ty:make-t_con 'm 'a '()) (ty:make-t_con 'm 'a '()))
  (check-equal! "t_con same: ok" '() (diags! s))
  (unify! s (ty:make-t_con 'm 'a '()) (ty:make-t_con 'm 'b '()))
  (let ([d (one-diag! s)])
    (check-equal! "t_con differ: message"
                  "this expression has type m:b, but m:a was expected"
                  (and d (msg d)))))

(let ([s (checker)])
  (unify! s (t-opaque 'sfd) (t-opaque 'sfd))
  (check-equal! "t_opaque same: ok" '() (diags! s))
  (unify! s (t-opaque 'sfd) (t-opaque 'annotation))
  (check! "t_opaque differ: diag" (diag:diag? (one-diag! s))))

(let ([s (checker)])
  (unify! s (ty:make-t_rec '(a b) 'job) (ty:make-t_rec '(a b) 'job))
  (check-equal! "t_rec same: ok" '() (diags! s))
  (unify! s (ty:make-t_rec '(a b) 'job) (ty:make-t_rec '(a b) 'task))
  (check! "t_rec differ: diag" (diag:diag? (one-diag! s))))

(check-error! "t_gen left: panic"
              (lambda () (unify! (checker) (ty:make-t_gen 0) num)))
(check-error! "t_gen right: panic"
              (lambda () (unify! (checker) num (ty:make-t_gen 0))))

(let ([s (checker)])
  (unify-res! s (one num) (one str))
  (let ([d (one-diag! s)])
    (check-equal! "res one/one: the type message"
                  "this expression has type string, but number was expected"
                  (and d (msg d)))))

(let* ([s (checker)] [a (make-var s)] [b (make-var s)])
  (unify-res! s (many (list a b)) (many (list num str)))
  (check-equal! "many/many binds" (list num str) (list (deep-deref a) (deep-deref b)))
  (check-equal! "many/many: no diag" '() (diags! s)))

(let ([s (checker)])
  (unify-res! s (many (list num num)) (many (list num num num)))
  (let ([d (one-diag! s)])
    (check! "many 2/3: values_count" (and d (diag:values_count? (code d))))
    (check-equal! "many 2/3: message" "wrong number of values: expected 2, got 3"
                  (and d (msg d)))))

(let ([s (checker)])
  (unify-res! s (one num) (many (list num num)))
  (let ([d (one-diag! s)])
    (check! "one/many: values_count" (and d (diag:values_count? (code d))))
    (check-equal! "one/many message"
                  "multiple values where one value is expected"
                  (and d (msg d))))
  (unify-res! s (many (list num num)) (one num))
  (check-equal! "many/one message" "one value where 2 values are expected"
                (let ([d (one-diag! s)]) (and d (msg d)))))

(let* ([s (checker)] [r (make-var s)])
  (unify-res! s r (many (list num)))
  (check! "res var/many binds" (ground? (deep-deref r)))
  (check-equal! "the value" (list num) (ty:many-types (deep-deref r))))

(let* ([s (checker)] [a (make-var s)] [b (make-var s)] [c (make-var s)]
       [d (make-var s)] [e (make-var s)])
  (unify! s (ty:make-t_hashtable sym (t-list a)) (ty:make-t_hashtable sym (t-list num)))
  (unify! s (ty:make-t_vector b) (ty:make-t_vector str))
  (unify! s (ty:make-t_box c) (ty:make-t_box ty:t_bool))
  (unify! s (ty:make-t_opt d) (ty:make-t_opt ty:t_char))
  (unify! s (ty:make-t_parameter e) (ty:make-t_parameter ty:t_datum))
  (check-equal! "hashtable, vector, box, opt, parameter bind"
                (list num str ty:t_bool ty:t_char ty:t_datum)
                (map deep-deref (list a b c d e)))
  (check-equal! "hashtable etc.: no diag" '() (diags! s)))

(let ([s (checker)])
  (unify! s num str)
  (unify! s (t-list num) num)
  (let ([ds (diags! s)])
    (check-equal! "two diags in report order"
                  (list "this expression has type string, but number was expected"
                        "this expression has type number, but list(number) was expected")
                  (map msg ds)))
  (check-equal! "second collect: none" '() (diags! s)))

(let* ([s (checker)]
       [_ (unify! s num str)]
       [d (one-diag! s)]
       [l (diag:diag-loc d)])
  (check! "diag ground" (ground? d))
  (check-equal! "loc"
                (list "t.sls" 3 5)
                (list (sx:loc-file l) (sx:loc-line l) (sx:loc-col l)))
  (check! "severity error" (diag:error? (diag:diag-severity d)))
  (check-equal! "no details" '() (diag:diag-details d)))

(let* ([s (checker)] [a (make-var s)])
  (unify! s a (fun (list a) num))
  (check-equal! "occurs inside a fun: message"
                "infinite type: α = α → number"
                (let ([d (one-diag! s)]) (and d (msg d)))))

(let* ([s (checker)] [a (make-var s)])
  (unify! s a a)
  (check-equal! "same var both sides: no diag" '() (diags! s))
  (check! "same var both sides: unbound" (unbound? a)))

(let ([s (checker)])
  (unify-res! s (many (list num num)) (many (list str str)))
  (check-equal! "many/many with two bad elements: two diags" 2
                (length (diags! s))))

(let* ([s (checker)] [r1 (make-var s)] [r2 (make-var s)])
  (unify-res! s r1 r2)
  (unify-res! s r2 (one num))
  (check-equal! "unify_res var/var then one: no diag" '() (diags! s))
  (check-equal! "unify_res var/var then one: both bound" (list num num)
                (map (lambda (r) (ty:one-type (deep-deref r))) (list r1 r2))))

;; A result that holds itself: an infinite type, not a values diag.
(let* ([s (checker)] [r (make-var s)])
  (unify-res! s r (one (ty:make-t_fun '() ty:t_no_rest r)))
  (check-equal! "unify_res occurs: message"
                "infinite type: α = () → α"
                (let ([d (one-diag! s)]) (and d (msg d)))))

(let* ([s (checker)] [a (make-var s)])
  (unify-res! s (one a) (many '()))
  (check-equal! "unify_res one/values(): message"
                "no value where one value is expected"
                (let ([d (one-diag! s)]) (and d (msg d)))))

(let* ([s (checker)] [a (make-var s)])
  (unify! s (ty:make-t_con 'shapes 'tree (list a num))
          (ty:make-t_con 'shapes 'tree (list str str)))
  (check-equal! "t_con arg mismatch: message"
                (string-append "this expression has type shapes:tree(string, string), "
                               "but shapes:tree(α, number) was expected")
                (let ([d (one-diag! s)]) (and d (msg d))))
  (check! "t_con arg mismatch: nothing bound" (unbound? a)))

(let ([s (checker)])
  (unify! s (ty:make-t_opaque 'a 'foo) (ty:make-t_opaque 'a 'foo))
  (check-equal! "t_opaque same module and name: ok" '() (diags! s))
  (unify! s (ty:make-t_opaque 'a 'foo) (ty:make-t_opaque 'b 'foo))
  (check! "t_opaque same name, other module: diag" (diag:diag? (one-diag! s))))

;;; Instantiate and generalize

(define g0 (ty:make-t_gen 0))

;; The index of a t_gen, or #f. Records are not equal?.
(define (gen-of t) (and (ty:t_gen? t) (ty:t_gen-index t)))

(let* ([s (checker)] [a (make-var s)] [sch (gen s (fun (list a) a) (list a))])
  (check! "gen fun([α], α) is ground" (ground? sch))
  (check-equal! "gen fun([α], α): arg" '(0) (map gen-of (ty:t_fun-args sch)))
  (check-equal! "gen fun([α], α): res" 0 (gen-of (ty:one-type (ty:t_fun-res sch)))))

(let* ([s (checker)] [a (make-var s)] [b (make-var s)]
       [sch (gen s (t-pair a b) (list b))])
  (check-equal! "gen pair(α, β) over β: snd is t_gen(0)" 0 (gen-of (ty:t_pair-snd sch)))
  (check! "gen pair(α, β) over β: α stays the same var"
          (eq? (deref a) (deref (ty:t_pair-fst sch)))))

(let* ([s (checker)] [a (make-var s)] [b (make-var s)]
       [sch (gen s (t-pair b a) (list a b))])
  (check-equal! "gen order follows the type, not the list"
                '(0 1)
                (list (gen-of (ty:t_pair-fst sch)) (gen-of (ty:t_pair-snd sch)))))

(let* ([s (checker)] [a (make-var s)] [b (make-var s)] [c (make-var s)]
       [sch (gen s (t-pair b a) (list c a b))])
  (check-equal! "gen: a var not in the type takes no number"
                '(0 1)
                (list (gen-of (ty:t_pair-fst sch)) (gen-of (ty:t_pair-snd sch)))))

(let* ([s (checker)] [a (make-var s)] [b (make-var s)]
       [sch (gen s (ty:make-t_fun (list (ty:make-t_con 'm 't (list a)))
                                  ty:t_no_rest
                                  (many (list b a)))
                 (list a b))])
  (check-equal! "gen through t_con and many"
                '((0) (1 0))
                (list (map gen-of (ty:t_con-args (car (ty:t_fun-args sch))))
                      (map gen-of (ty:many-types (ty:t_fun-res sch))))))

(let* ([s (checker)]
       [g1 (ty:make-t_gen 1)]
       [sch (ty:make-t_fun (list (ty:make-t_con 'm 't (list g0)))
                           ty:t_no_rest
                           (many (list g0 (t-list g1))))]
       [t (inst s sch)]
       [con-arg (car (ty:t_con-args (car (ty:t_fun-args t))))]
       [vals (ty:many-types (ty:t_fun-res t))])
  (check-equal! "inst through t_con and many: text"
                "m:t(α) → values(α, list(β))" (text s t))
  (check! "inst through t_con and many: shared var"
          (and (unbound? con-arg) (eq? (deref con-arg) (deref (car vals))))))

(let* ([s (checker)]
       [sch (fun (list g0) g0)]
       [t1 (inst s sch)]
       [t2 (inst s sch)])
  (unify! s (car (ty:t_fun-args t1)) num)
  (check-equal! "inst: sharing kept" num (deep-deref (ty:one-type (ty:t_fun-res t1))))
  (check! "inst: two calls are independent"
          (unbound? (car (ty:t_fun-args t2))))
  (check! "inst: second's result unbound too"
          (unbound? (ty:one-type (ty:t_fun-res t2)))))

(let* ([s (checker)] [t (t-pair num (t-list str))])
  (check-equal! "inst of a ground scheme: same text" (text s t) (text s (inst s t)))
  (check! "inst of a ground scheme: ground" (ground? (inst s t))))

(let* ([s (checker)] [e (make-var s)]
       [t2 (inst s (t-pair g0 e))])
  (check! "inst keeps env vars" (eq? (deref e) (deref (ty:t_pair-snd t2)))))

(let* ([s (checker)] [a (make-var s)] [b (make-var s)]
       [t (fun* (list (fun (list a) b) (t-list a)) a (t-list b))]
       [back (inst s (gen s t (list a b)))])
  (check-equal! "round trip text" (text s t) (text s back))
  (check-equal! "round trip text value" "(α → β) list(α) α* → list(β)" (text s back)))

(let* ([s (checker)] [a (make-var s)] [r (make-var s)])
  (check-error! "gen with an unbound res: panic"
                (lambda () (gen s (ty:make-t_fun (list a) ty:t_no_rest r) (list a)))))

;;; Printer

(check-equal! "print constants"
              '("number" "string" "bool" "symbol" "char" "void" "datum" "any"
                "condition")
              (map text1 (list ty:t_number ty:t_string ty:t_bool ty:t_symbol
                               ty:t_char ty:t_void ty:t_datum ty:t_any
                               ty:t_condition)))

(check-equal! "print list(pair(symbol, number))" "list(pair(symbol, number))"
              (text1 (t-list (t-pair sym num))))

(let* ([s (checker)] [a (make-var s)])
  (check-equal! "print α → α" "α → α" (text s (fun (list a) a))))

(let* ([s (checker)] [a (make-var s)] [b (make-var s)])
  ;; The order is the order in the type, not the order of make-var.
  (check-equal! "print first appearance" "α → β" (text s (fun (list b) a))))

(let* ([s (checker)] [a (make-var s)] [b (make-var s)] [c (make-var s)])
  (check-equal! "print α β → γ" "α β → γ" (text s (fun (list a b) c))))

(check-equal! "print number* → number" "number* → number"
              (text1 (fun* '() num num)))
(check-equal! "print string number* → void" "string number* → void"
              (text1 (fun* (list str) num ty:t_void)))
(check-equal! "print () → void" "() → void" (text1 (fun '() ty:t_void)))

(let* ([s (checker)] [a (make-var s)] [b (make-var s)])
  (check-equal! "print (α → β) list(α) → list(β)" "(α → β) list(α) → list(β)"
                (text s (fun (list (fun (list a) b) (t-list a)) (t-list b)))))

(let* ([s (checker)] [a (make-var s)] [b (make-var s)] [c (make-var s)])
  (check-equal! "print α → (β → γ)" "α → (β → γ)"
                (text s (fun (list a) (fun (list b) c)))))

(check-equal! "print values result"
              "textual_port sfd number → values(opt(annotation), number)"
              (text1 (ty:make-t_fun
                      (list (t-opaque 'textual_port) (t-opaque 'sfd) num)
                      ty:t_no_rest
                      (many (list (ty:make-t_opt (t-opaque 'annotation)) num)))))

(let* ([s (checker)] [a (make-var s)])
  (check-equal! "print hashtable, box, vector, parameter"
                '("hashtable(symbol, list(number))" "box(α)" "vector(number)"
                  "parameter(bool)")
                (map (lambda (t) (text s t))
                     (list (ty:make-t_hashtable sym (t-list num)) (ty:make-t_box a)
                           (ty:make-t_vector num) (ty:make-t_parameter ty:t_bool)))))

(check-equal! "print schema types" '("sample_core:expr" "shapes:tree(number)")
              (map text1 (list (ty:make-t_con 'sample_core 'expr '())
                               (ty:make-t_con 'shapes 'tree (list num)))))

(check-equal! "print a record bare" "job" (text1 (ty:make-t_rec '(a b) 'job)))

(check-equal! "print t_gen" "α → α" (text1 (fun (list g0) g0)))

(let* ([s (checker)]
       [vars (let loop ([i 0])
               (if (= i 25) '() (cons (make-var s) (loop (+ i 1)))))])
  (check! "print 25 vars: ends in α1"
          (let ([t (text s (fun (list-head vars 24) (list-ref vars 24)))])
            (string=? "α1" (substring t (- (string-length t) 2)
                                      (string-length t))))))

(check-equal! "res_text many([])" "values()" (res-text (checker) (many '())))
(check-equal! "res_text one(number)" "number" (res-text (checker) (one num)))
(let* ([s (checker)] [r (make-var s)])
  (check-equal! "res_text var" "α" (res-text s r)))

(let ([e (make-var (checker))])
  (check-equal! "print a scheme with an env var: markers first" "α → β"
                (text1 (fun (list g0) e))))

(let* ([s (checker)] [a (make-var s)] [b (make-var s)])
  (check-equal! "print values elements like parameters"
                "values((α → β), number)"
                (res-text s (many (list (fun (list a) b) num)))))

(let ([s (checker)])
  (check-error! "print an unbound rest_ty: panic"
                (lambda ()
                  (text s (ty:make-t_fun '() (make-var s) (one num))))))
