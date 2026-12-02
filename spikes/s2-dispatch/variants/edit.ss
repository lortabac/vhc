;;; Makes the variant files of spike S2 from the baselines (S06.T01a, T01b).
;;;   scheme -q --script edit.ss [--noop-ok NAME]... BASELINE-DIR OUT-DIR
;;; Reads BASELINE-DIR/{S2Lib,S2Dispatch,S2Force,S2Calls}.ss and writes one
;;; file per variant into OUT-DIR: MODULE.VARIANT.ss. regen.sh runs it
;;; into scratch and diffs the result against variants/.
;;; An edit that changes nothing dies, unless its variant (NAME, e.g.
;;; S2Calls.value) is given with --noop-ok.
;;;
;;; Each variant is a small edit of today's code, done here so it is
;;; the same in every loop copy and follows the baseline when codegen
;;; changes. The forms are printed with pretty-print, as --dump-scheme
;;; does, so `diff baseline/X.ss variants/X.V.ss` shows only the edit.
;;; The edits are listed in main; each file starts with a comment that
;;; names its edit.
;;;
;;; The names the edits add to the generated code (%tags, %sink, %t,
;;; %prtd, %crtd, %crr, %xrtd, %ptree, %trtd, %addc, %x) start with % like
;;; codegen's own temporaries (%r, %w, %rtd): they can't clash with a
;;; Haskell name.
;;;
;;; Exit 0 ok, 2 bad usage, a baseline shape this script does not
;;; know, or an edit that changes nothing (codegen changed: fix the
;;; edit).

(define (die msg)
  (display (string-append "edit.ss: " msg "\n") (current-error-port))
  (exit 2))

;; The variants that may be no-ops (--noop-ok).
(define noop-ok '())

;; new, the body of variant name made from the body old. Dies if they
;; are equal, unless name is in noop-ok.
(define (edited name new old)
  (when (and (equal? new old) (not (member name noop-ok)))
    (die (string-append name ": the edit changes nothing (codegen changed: fix it)")))
  new)

(define (read-forms path)
  (unless (file-exists? path) (die (string-append "no such file: " path)))
  (call-with-input-file path
    (lambda (p)
      (let loop ([acc '()])
        (let ([x (read p)])
          (if (eof-object? x) (reverse acc) (loop (cons x acc))))))))

(define (write-forms path header forms)
  (call-with-output-file path
    (lambda (p)
      (for-each (lambda (l) (display ";;; " p) (display l p) (newline p)) header)
      (for-each (lambda (f) (pretty-print f p)) forms))
    'replace))

;; x with each part rewritten by f, top down: where (f y) gives a
;; value, that value replaces y and is not looked into.
(define (rewrite f x)
  (cond
    [(f x) => (lambda (y) y)]
    [(list? x) (map (lambda (y) (rewrite f y)) x)]
    [(pair? x) (cons (rewrite f (car x)) (rewrite f (cdr x)))]
    [else x]))

;; The first part of x that pred accepts, or #f.
(define (find-part pred x)
  (cond
    [(pred x) x]
    [(pair? x) (or (find-part pred (car x)) (find-part pred (cdr x)))]
    [else #f]))

(define (head? x sym) (and (pair? x) (eq? (car x) sym)))

(define (filter-map f xs)
  (fold-right (lambda (x acc) (let ([y (f x)]) (if y (cons y acc) acc))) '() xs))

;;; The module shape: (import (vhc runtime)) then one
;;; (let-syntax (BINDING ...) BODY ...).

(define (module-parts forms)
  (unless (and (= (length forms) 2) (head? (car forms) 'import)
               (head? (cadr forms) 'let-syntax))
    (die "a module is not (import ...) (let-syntax ...)"))
  (values (cadr (cadr forms)) (cddr (cadr forms))))

(define (make-module bindings body)
  (list '(import (vhc runtime)) `(let-syntax ,bindings ,@body)))

;; Edits the forms of the defines named in names with f (rewrite).
(define (edit-defines names f body)
  (map (lambda (form)
         (if (and (head? form 'define) (memq (cadr form) names))
             (rewrite f form)
             form))
       body))

;; The defines of body whose name starts with prefix (a string).
(define (names-with-prefix prefix body)
  (let ([n (string-length prefix)])
    (filter (lambda (s)
              (let ([t (symbol->string s)])
                (and (>= (string-length t) n) (string=? (substring t 0 n) prefix))))
            (map cadr (filter (lambda (f) (head? f 'define)) body)))))

;;; Con tags, from S2Lib's register-tag-table! forms.

;; (rtd-uid (%rtd UID NAME N)) = UID.
(define (rtd-form? x) (and (head? x '%rtd) (= (length x) 4)))
(define (rtd-uid r) (cadr r))

;; The (cons KEY TAG) entries of a register-tag-table! form.
(define (table-entries t) (cdr (caddr t)))

;; ((uid . tag) ...) and ((type . uids) ...) of the tag tables.
(define (tag-tables body)
  (let ([tables (filter (lambda (f) (head? f 'register-tag-table!)) body)])
    (values
     (apply append
            (map (lambda (t)
                   (filter-map (lambda (e)
                                 (and (rtd-form? (cadr e))
                                      (cons (rtd-uid (cadr e)) (caddr e))))
                               (table-entries t)))
                 tables))
     (map (lambda (t)
            (cons (cadr (cadr t))
                  (filter-map (lambda (e) (and (rtd-form? (cadr e)) (rtd-uid (cadr e))))
                              (table-entries t))))
          tables))))

;; The (uid . tag) pairs of tags whose con is of one of types.
(define (tags-of-types tags tables types)
  (filter (lambda (p)
            (exists (lambda (t) (and (memq (car t) types) (member (car p) (cdr t))))
                    tables))
          tags))

;; body without the tag tables of types.
(define (drop-tables types body)
  (filter (lambda (f)
            (not (and (head? f 'register-tag-table!) (memq (cadr (cadr f)) types))))
          body))

;;; Dispatch

;; A record part of a case (Note [Data] in (vhc backend codegen)):
;;   (let ([%r (record-rtd S)]) (cond [(eq? %r RTD) BODY] ... [else BODY]))
(define (dispatch-form? x)
  (and (head? x 'let) (= (length x) 3)
       (let ([bs (cadr x)])
         (and (list? bs) (= (length bs) 1) (eq? (car (car bs)) '%r)
              (head? (cadr (car bs)) 'record-rtd)))
       (head? (caddr x) 'cond)))

;; One alt of a record part: its tag, its rtd form and its body.
(define-record-type alt (fields tag rtd body))

;; The scrutinee and the alts of a dispatch form.
(define (dispatch-parts x tags)
  (let ([s (cadr (cadr (car (cadr x))))])
    (values
     s
     (map (lambda (clause)
            (let* ([rtd (if (eq? (car clause) 'else)
                            ;; The last con: its rtd is in the field read.
                            (find-part rtd-form? (cdr clause))
                            (caddr (car clause)))]
                   [tag (and rtd (assoc (rtd-uid rtd) tags))])
              (unless (and tag (= (length clause) 2))
                (die "a cond clause of a record part has an unknown shape"))
              (make-alt (cdr tag) rtd (cadr clause))))
          (cdr (caddr x))))))

(define (sort-alts alts) (sort (lambda (a b) (< (alt-tag a) (alt-tag b))) alts))

;; (case KEY [(TAG) BODY] ... [else BODY]): the last alt is the else.
(define (case-of-tags key alts)
  `(case ,key
     ,@(let loop ([as alts])
         (if (null? (cdr as))
             (list `(else ,(alt-body (car as))))
             (cons `((,(alt-tag (car as))) ,(alt-body (car as))) (loop (cdr as)))))))

;; A balanced tree over the sorted alts: (test HI-ALTS) picks the
;; upper half, as (fx< %t TAG) or a record? test does.
(define (tree-of alts test)
  (let tree ([as (sort-alts alts)])
    (if (null? (cdr as))
        (alt-body (car as))
        (let* ([n (quotient (length as) 2)]
               [lo (list-head as n)]
               [hi (list-tail as n)])
          `(if ,(test lo hi) ,(tree lo) ,(tree hi))))))

;; (let ([%t KEY]) TREE): a tree of (fx< %t TAG) tests.
(define (tree-of-tags key alts)
  `(let ([%t ,key])
     ,(tree-of alts (lambda (lo hi) `(fx< %t ,(alt-tag (car hi)))))))

;; Rewrites every record part of body with (new S ALTS).
(define (edit-dispatch body tags new)
  (rewrite (lambda (x)
             (and (dispatch-form? x)
                  (let-values ([(s alts) (dispatch-parts x tags)])
                    (new s alts))))
           body))

;; Only the K = 20 parts get a tree; the others stay linear.
(define (tree-for-k20 linear tree)
  (lambda (s alts) (if (= (length alts) 20) (tree s alts) (linear s alts))))

(define (recchain s alts)
  `(cond
     ,@(let loop ([as alts])
         (if (null? (cdr as))
             (list `(else ,(alt-body (car as))))
             (cons `((record? ,s ,(alt-rtd (car as))) ,(alt-body (car as)))
                   (loop (cdr as)))))))

(define (tagtab-key s) `(data->tag ,s))
(define (eqht-key s) `(eq-hashtable-ref %tags (record-rtd ,s) #f))
(define (tagfield-key s) `((record-accessor (%prtd) 0) ,s))

;; The eq-hashtable of variant eqht: one for all cons, filled once.
(define (eqht-defines body)
  (let ([rtds (filter-map (lambda (f)
                            (and (head? f 'register-tag-table!)
                                 (filter-map (lambda (e) (and (rtd-form? (cadr e)) e))
                                             (table-entries f))))
                          body)])
    (cons '(define %tags (make-eq-hashtable))
          (map (lambda (e) `(eq-hashtable-set! %tags ,(cadr e) ,(caddr e)))
               (apply append rtds)))))

;;; Tag field (variant tagfield, against spec 8.1: a reference only)

;; The parent rtd: one immutable field, the tag. Not sealed.
(define tagged-rtd-expr
  '(make-record-type-descriptor 's2:tagged #f 's2:tagged%tf #f #f
     '#((immutable tag))))

;; %prtd: the parent rtd. %crtd UID NAME N: a con rtd with parent
;; s2:tagged, sealed, uid UID%tf, N mutable fields. Both made at
;; expand time, as %rtd is, so the record ops on them are inline.
(define tagfield-bindings
  `([%prtd (lambda (x)
             (syntax-case x ()
               [(k) (datum->syntax #'k (list 'quote ,tagged-rtd-expr))]))]
    [%crtd (lambda (x)
             (syntax-case x ()
               [(k uid name n)
                (datum->syntax
                  #'k
                  (list
                    'quote
                    (make-record-type-descriptor
                      (syntax->datum #'name)
                      ,tagged-rtd-expr
                      (string->symbol (string-append (syntax->datum #'uid) "%tf"))
                      #t
                      #f
                      (list->vector
                        (map (lambda (i)
                               (list 'mutable
                                     (string->symbol
                                       (string-append "f" (number->string i)))))
                             (iota (syntax->datum #'n)))))))]))]))

;; The rtd forms of the tagged cons become %crtd; a con build gets
;; the tag as its first arg.
(define (tagfield-rtds tags)
  (lambda (x)
    (cond
      [(and (pair? x) (head? (car x) 'record-constructor) (rtd-form? (cadr (car x)))
            (assoc (rtd-uid (cadr (car x))) tags))
       => (lambda (tag)
            `((record-constructor (%crtd ,@(cdr (cadr (car x))))) ,(cdr tag) ,@(cdr x)))]
      [(and (rtd-form? x) (assoc (rtd-uid x) tags))
       `(%crtd ,@(cdr x))]
      [else #f])))

;;; Tag in the rtd (variant rtdtag)

;; The rtd of con rtds: a record type whose instances are record types
;; (parent #!base-rtd), with one field, the tag.
(define con-rtd-expr
  '(make-record-type-descriptor 's2:con-rtd #!base-rtd 's2:con-rtd%xt #f #f
     '#((immutable tag))))

;; %crr: that rtd. %xrtd UID NAME N TAG: a con rtd as make-con-rtd
;; makes it (sealed, no parent, N mutable fields), uid UID%xt, but an
;; instance of s2:con-rtd holding TAG. Only Chez's undocumented
;; $make-record-type-descriptor (s/record.ss) takes a base rtd other
;; than #!base-rtd; it is not exported, so ($primitive 3 ...) names
;; it (3: no argument checks, as the rest of the generated code).
(define rtdtag-bindings
  `([%crr (lambda (x)
            (syntax-case x ()
              [(k) (datum->syntax #'k (list 'quote ,con-rtd-expr))]))]
    [%xrtd (lambda (x)
             (syntax-case x ()
               [(k uid name n tag)
                (datum->syntax
                  #'k
                  (list
                    'quote
                    (($primitive 3 $make-record-type-descriptor)
                      ,con-rtd-expr
                      (syntax->datum #'name)
                      #f
                      (string->symbol (string-append (syntax->datum #'uid) "%xt"))
                      #t
                      #f
                      (let ([n (syntax->datum #'n)]) (cons n (- (expt 2 n) 1)))
                      '%xrtd
                      (syntax->datum #'tag))))]))]))

;; Every rtd form of a con with a tag becomes %xrtd with that tag.
(define (rtdtag-rtds tags)
  (lambda (x)
    (and (rtd-form? x)
         (let ([tag (assoc (rtd-uid x) tags)])
           (and tag `(%xrtd ,@(cdr x) ,(cdr tag)))))))

(define (rtdtag-key s) `((record-accessor (%crr) 0) (record-rtd ,s)))

;;; Parent-rtd tree (variant parenttree)

;; %ptree node LO HI K: a field-less, non-sealed rtd for the tags
;; LO..HI-1 of a K-con type, child of the node that holds it (none
;; under the root 0..K-1). %ptree con UID NAME N TAG K: the con rtd,
;; sealed, N mutable fields, uid UID%pt, child of the node of TAG.
;; The split is the one of tree-of: mid = lo + (hi - lo) quot 2.
;; Documented API only, but a con rtd then has a parent (spec 8.1
;; and D200 say sealed, no parent).
(define ptree-binding
  `[%ptree
    (lambda (x)
      (define (sym . parts)
        (string->symbol
          (apply string-append
                 (map (lambda (p) (if (number? p) (number->string p) p)) parts))))
      (define (node lo hi k)
        (make-record-type-descriptor (sym "s2:node" k "-" lo "-" hi)
          (parent-of lo hi k) (sym "s2:node" k "-" lo "-" hi "%pt") #f #f
          ;; No field, in the (n . mask) form the con rtds use: Chez
          ;; wants parent and child in the same form.
          (cons 0 0)))
      (define (parent-of lo hi k)
        (let loop ([a 0] [b k])
          (let ([m (+ a (quotient (- b a) 2))])
            (cond
              [(or (and (= lo a) (= hi m)) (and (= lo m) (= hi b)))
               (if (and (= a 0) (= b k)) #f (node a b k))]
              [(< lo m) (loop a m)]
              [else (loop m b)]))))
      (syntax-case x ()
        [(k kind lo hi n)
         (eq? (syntax->datum #'kind) 'node)
         (datum->syntax #'k
           (list 'quote (node (syntax->datum #'lo) (syntax->datum #'hi)
                              (syntax->datum #'n))))]
        [(k kind uid name n tag kk)
         (eq? (syntax->datum #'kind) 'con)
         (let ([n (syntax->datum #'n)] [tag (syntax->datum #'tag)])
           (datum->syntax #'k
             (list 'quote
                   (make-record-type-descriptor (syntax->datum #'name)
                     (parent-of tag (+ tag 1) (syntax->datum #'kk))
                     (sym (syntax->datum #'uid) "%pt") #t #f
                     (cons n (- (expt 2 n) 1))))))]))])

;; Every rtd form of a con in tags (T20's) becomes %ptree con.
(define (ptree-rtds tags k)
  (lambda (x)
    (and (rtd-form? x)
         (let ([tag (assoc (rtd-uid x) tags)])
           (and tag `(%ptree con ,@(cdr x) ,(cdr tag) ,k))))))

;; A K = 20 record part as a tree of (record? S NODE): NODE is the
;; lower half's node rtd, or its con rtd when the half is one con.
;; #f for other parts: edit-dispatch then leaves them as they are.
(define (ptree-dispatch s alts)
  (define (lower lo)
    (if (null? (cdr lo))
        (alt-rtd (car lo))
        `(%ptree node ,(alt-tag (car lo)) ,(+ 1 (alt-tag (car (last-pair lo)))) 20)))
  (if (= (length alts) 20)
      (tree-of alts (lambda (lo hi) `(record? ,s ,(lower lo))))
      #f))

;;; Forcing

(define (copies prefix)
  (map (lambda (c) (string->symbol (string-append prefix c)))
       '("A" "B" "C")))

;; (if (thunk? F) (let ([%w (force-thunk F)]) STORE %w) F): the
;; write-back of a lazy field (Note [Write-back] in
;; (vhc backend codegen)).
(define (write-back? x)
  (and (head? x 'if) (= (length x) 4) (head? (cadr x) 'thunk?)
       (head? (caddr x) 'let) (eq? (car (car (cadr (caddr x)))) '%w)))

;; noforce: (whnf X) -> X.
(define (noforce x) (and (head? x 'whnf) (cadr x)))

;; The parts of (let ([T MK]) (let ([T1 (whnf T)]) BODY)), MK being
;; (make-thunk1 CODE ARG).
(define-record-type cheap (fields t mk arg t1 body))

(define (cheap-thunk x)
  (and (head? x 'let) (= (length x) 3)
       (head? (cadr (car (cadr x))) 'make-thunk1)
       (head? (caddr x) 'let)
       (head? (cadr (car (cadr (caddr x)))) 'whnf)
       (let ([mk (cadr (car (cadr x)))])
         (make-cheap (car (car (cadr x))) mk (caddr mk)
                     (car (car (cadr (caddr x)))) (caddr (caddr x))))))

;; direct: the thunk is not built, add1 is called.
(define (direct x)
  (let ([c (cheap-thunk x)])
    (and c `(let ([,(cheap-t1 c) (main:S2Lib.add1 ,(cheap-arg c))]) ,(cheap-body c)))))

;; alloc-only: the thunk is built and stored in %sink (else cp0 drops
;; it), never forced; add1 is called.
(define (alloc-only x)
  (let ([c (cheap-thunk x)])
    (and c
         `(let ([,(cheap-t c) ,(cheap-mk c)])
            (set! %sink ,(cheap-t c))
            (let ([,(cheap-t1 c) (main:S2Lib.add1 ,(cheap-arg c))]) ,(cheap-body c))))))

;; plain: the field as it is (a strict field). FieldwbT also forces
;; the field's value when it builds the Box, as for a strict field.
(define (plain x)
  (cond
    [(write-back? x) (cadddr x)]
    [(and (pair? x) (head? (car x) 'record-constructor) (= (length x) 2)
          (symbol? (cadr x)))
     `(,(car x) (whnf ,(cadr x)))]
    [else #f]))

;; whnf: force without the store.
(define (whnf-only x) (and (write-back? x) `(whnf ,(cadddr x))))

;;; Unsafe slot reads

;; A slot op thunkK-sJ or thunkK-sJ-set!: K, the field index J - 2 in
;; thunkK's own fields, and whether it is the setter.
(define-record-type slot (fields k index set?))

;; The slot op of sym, or #f.
(define (slot-op sym)
  (let* ([s (symbol->string sym)]
         [n (string-length s)])
    (and (> n 8) (string=? (substring s 0 5) "thunk")
         (char-numeric? (string-ref s 5))
         (string=? (substring s 6 8) "-s")
         (let* ([k (- (char->integer (string-ref s 5)) 48)]
                [rest (substring s 8 n)]
                [m (string-length rest)]
                [set? (and (> m 5) (string=? (substring rest (- m 5) m) "-set!"))]
                [j (string->number (if set? (substring rest 0 (- m 5)) rest))])
           (and j (make-slot k (- j 2) set?))))))

;; (thunkK-sJ X) -> ((record-accessor (%trtd K) J-2) X), and the same
;; for thunkK-sJ-set! with record-mutator. A thunk's code reads its
;; slots s2, s3, ... with the runtime's accessors, compiled at the
;; runtime's level (2): they check the record type. At level 3 the
;; record-accessor of a quoted rtd is a bare record-ref (cp0).
(define (unsafe x)
  (and (pair? x) (symbol? (car x))
       (let ([op (slot-op (car x))])
         (and op
              `((,(if (slot-set? op) 'record-mutator 'record-accessor)
                 (%trtd ,(slot-k op)) ,(slot-index op))
                ,@(cdr x))))))

;; %trtd K: the rtd of thunkK, taken from a thunk built at expand time
;; (the runtime exports make-thunkK, not the rtd).
(define trtd-binding
  `[%trtd (lambda (x)
            (syntax-case x ()
              [(k n)
               (datum->syntax
                 #'k
                 (list
                   'quote
                   (record-rtd
                     (case (syntax->datum #'n)
                       [(2) (make-thunk2 #f 0 0)]
                       [(3) (make-thunk3 #f 0 0 0)]
                       [(4) (make-thunk4 #f 0 0 0 0)]
                       [(5) (make-thunk5 #f 0 0 0 0 0)]
                       [(6) (make-thunk6 #f 0 0 0 0 0 0)]
                       [(7) (make-thunk7 #f 0 0 0 0 0 0 0)]
                       [(8) (make-thunk8 #f 0 0 0 0 0 0 0 0)]
                       [else (syntax-error x "no thunk with that many slots")]))))]))])

;;; Calls (S06.T01b)

;; The define named name in body, or die.
(define (define-of name body)
  (let ([d (find (lambda (f) (and (head? f 'define) (eq? (cadr f) name))) body)])
    (unless d (die (string-append "no define " (symbol->string name))))
    d))

;; (from X ...) -> (to X ...).
(define (rename-call from to)
  (lambda (x) (and (head? x from) `(,to ,@(cdr x)))))

;;; Linkage

;; ADDC below is S2Lib's addc, a (lambda (a b) ...): the same body in
;; every linkage variant.

;; cell-same: a copy main:S2Calls.addc here, called through its own
;; top-level variable.
(define cell-same (rename-call 'main:S2Lib.addc 'main:S2Calls.addc))

;; known: (define goLinkX (letrec ([%addc ADDC]) LAMBDA)), so Chez
;; calls a known procedure.
(define (known addc)
  (lambda (form)
    `(define ,(cadr form)
       (letrec ([%addc ,addc])
         ,(rewrite (rename-call 'main:S2Lib.addc '%addc) (caddr form))))))

;; inlined: (main:S2Lib.addc X Y) -> (ADDC X Y); cp0 does the rest.
(define (inlined addc)
  (lambda (x) (and (head? x 'main:S2Lib.addc) `(,addc ,@(cdr x)))))

;;; Paps and aliases

;; Does a thunk code's body give a lambda: (let (...) ... (let ([p
;; (lambda ...)]) p))? That is a pap of an imported fun: lowering
;; makes it a thunk (Note [Lets] and Note [Applications] in
;; (vhc backend lower)).
(define (pap-body? e)
  (and (head? e 'let) (= (length e) 3)
       (let ([bs (cadr e)] [b (caddr e)])
         (or (and (symbol? b) (= (length bs) 1) (eq? (car (car bs)) b)
                  (head? (cadr (car bs)) 'lambda))
             (pap-body? b)))))

;; value: (make-thunk1 CODE ARG) -> (let ([PARAM ARG]) BODY), CODE
;; being (lambda (%t PARAM) BODY) whose body is a pap: what T01d's
;; lowering would emit, the pap built at once.
(define (pap-value body)
  (lambda (x)
    (and (head? x 'make-thunk1)
         (let* ([code (caddr (define-of (cadr x) body))]
                [params (cdr (cadr code))])
           (and (pap-body? (caddr code))
                (= (length params) (length (cddr x)))
                `(let ,(map list params (cddr x)) ,(caddr code)))))))

;; The target of an alias CAF X: its thunk code is (lambda (%t %n) V)
;; with V a fun var (inc = add1), or (let ([f LAMBDA]) f) (plusOne =
;; (+#) 1#). Gives the var or the LAMBDA: a call can use it as its
;; head.
(define (alias-target x body)
  (let ([rhs (caddr (define-of x body))])
    (unless (head? rhs 'make-thunk1) (die "an alias top is not a make-thunk1"))
    (let ([v (caddr (caddr (define-of (cadr rhs) body)))])
      (cond
        [(symbol? v) v]
        [(and (head? v 'let) (symbol? (caddr v)) (head? (cadr (car (cadr v))) 'lambda))
         (cadr (car (cadr v)))]
        [else (die "an alias top of unknown shape")]))))

;; The eta lambda of an alias target: (lambda (%x) (V %x)) for a var
;; V, the LAMBDA itself otherwise.
(define (eta-of target)
  (if (symbol? target) `(lambda (%x) (,target %x)) target))

;; (let ([H (whnf X)]) BODY), BODY with (apply1 H ARG): the call of an
;; alias top X. Gives BODY with (HEAD ARG) for that apply1.
(define (alias-call heads)
  (lambda (x)
    (and (head? x 'let) (= (length x) 3) (= (length (cadr x)) 1)
         (let* ([rhs (cadr (car (cadr x)))]
                [h (car (car (cadr x)))]
                [p (and (head? rhs 'whnf) (assq (cadr rhs) heads))])
           (and p
                (rewrite (lambda (y)
                           (and (head? y 'apply1) (eq? (cadr y) h)
                                `(,(cdr p) ,@(cddr y))))
                         (caddr x)))))))

;;; Main

(define (main base out)
  (define-values (lib-b lib-body)
    (module-parts (read-forms (string-append base "/S2Lib.ss"))))
  (define-values (dis-b dis-body)
    (module-parts (read-forms (string-append base "/S2Dispatch.ss"))))
  (define-values (for-b for-body)
    (module-parts (read-forms (string-append base "/S2Force.ss"))))
  (define-values (cal-b cal-body)
    (module-parts (read-forms (string-append base "/S2Calls.ss"))))
  (define-values (tags tables) (tag-tables lib-body))
  ;; The types the tag-field variant tags: P2 for the alloc rows.
  (define tagged-types
    '(main:S2Lib.T2 main:S2Lib.T5 main:S2Lib.T20 main:S2Lib.M5 main:S2Lib.P2))
  (define tagged (tags-of-types tags tables tagged-types))
  (define t20 (tags-of-types tags tables '(main:S2Lib.T20)))
  (define (file name) (string-append out "/" name ".ss"))
  (define (dispatch-variant name header new extra-bindings extra-defines)
    (write-forms (file name) header
                 (make-module (append dis-b extra-bindings)
                              (append extra-defines
                                      (edited name (edit-dispatch dis-body tags new)
                                              dis-body)))))
  (define (force-variant name header prefixes f extra-defines)
    (write-forms (file name) header
                 (make-module for-b
                              (append extra-defines
                                      (edited name
                                              (edit-defines
                                               (apply append (map copies prefixes))
                                               f for-body)
                                              for-body)))))
  (define (linear key) (lambda (s alts) (case-of-tags (key s) alts)))
  (define (tree key) (lambda (s alts) (tree-of-tags (key s) alts)))
  (define tree-line "A K = 20 record part is a balanced (fx< %t TAG) tree.")
  (define (rows v) (string-append "Rows: s2.dispatch.*." v "."))
  (define (tf-header v)
    (list (string-append "Variant " v " of baseline/S2Dispatch.ss (made by edit.ss).")
          "Reference only: a tag field is against spec 8.1. The cons of T2, T5,"
          "T20, M5 and P2 get a parent record s2:tagged whose field 0 is the tag"
          "(%prtd, %crtd); a record part is a case on that field."
          "Needs S2Lib.tagfield.ss (the objects are built there)."))
  (define (rt-header v)
    (list (string-append "Variant " v " of baseline/S2Dispatch.ss (made by edit.ss).")
          "The con rtds hold their tag: they are instances of s2:con-rtd"
          "(%crr, %xrtd), made with Chez's undocumented"
          "$make-record-type-descriptor. The objects are unchanged (spec 8.1)."
          "A record part is a case on ((record-accessor (%crr) 0) (record-rtd S))."
          "Needs S2Lib.rtdtag.ss (the objects are built there)."))
  (define (tagfield-dis body) (rewrite (tagfield-rtds tagged) body))
  (define (rtdtag-dis body) (rewrite (rtdtag-rtds tags) body))
  (when (null? tags) (die "no tag tables in S2Lib"))
  (when (null? (names-with-prefix "main:S2Force.go" for-body))
    (die "no go loops in S2Force"))
  ;; Dispatch
  (dispatch-variant "S2Dispatch.recchain"
    (list "Variant recchain of baseline/S2Dispatch.ss (made by edit.ss)."
          "Each record part tests (record? S RTD) per con, no (record-rtd S)."
          (rows "recchain"))
    recchain '() '())
  (dispatch-variant "S2Dispatch.tagtab"
    (list "Variant tagtab of baseline/S2Dispatch.ss (made by edit.ss)."
          "Each record part is (case (data->tag S) [(TAG) ...] ...): the runtime's"
          "tag table (an eq-hashtable, filled by S2Lib's register-tag-table!)."
          "data->tag also does whnf and the type tests again."
          (rows "tagtab"))
    (linear tagtab-key) '() '())
  (dispatch-variant "S2Dispatch.tagtab-tree"
    (list "Variant tagtab-tree of baseline/S2Dispatch.ss (made by edit.ss)."
          "As tagtab, but with %t = (data->tag S). Chez's case has no jump"
          "table: $case in s/syntax.ss makes a chain of eq? tests."
          "Other parts as tagtab."
          tree-line
          (rows "tagtab-tree"))
    (tree-for-k20 (linear tagtab-key) (tree tagtab-key)) '() '())
  (dispatch-variant "S2Dispatch.eqht"
    (list "Variant eqht of baseline/S2Dispatch.ss (made by edit.ss)."
          "A module eq-hashtable %tags maps each con rtd to its tag; each"
          "record part is (case (eq-hashtable-ref %tags (record-rtd S) #f) ...)."
          (rows "eqht"))
    (linear eqht-key) '() (eqht-defines lib-body))
  (dispatch-variant "S2Dispatch.eqht-tree"
    (list "Variant eqht-tree of baseline/S2Dispatch.ss (made by edit.ss)."
          "As eqht, other parts linear."
          tree-line
          (rows "eqht-tree"))
    (tree-for-k20 (linear eqht-key) (tree eqht-key)) '() (eqht-defines lib-body))
  ;; Tag field: S2Dispatch and S2Lib both change.
  (write-forms (file "S2Dispatch.tagfield")
               (append (tf-header "tagfield") (list (rows "tagfield")))
               (make-module (append dis-b tagfield-bindings)
                            (edited "S2Dispatch.tagfield"
                                    (tagfield-dis
                                     (edit-dispatch dis-body tags (linear tagfield-key)))
                                    dis-body)))
  (write-forms (file "S2Dispatch.tagfield-tree")
               (append (tf-header "tagfield-tree")
                       (list tree-line (rows "tagfield-tree")))
               (make-module (append dis-b tagfield-bindings)
                            (edited "S2Dispatch.tagfield-tree"
                                    (tagfield-dis
                                     (edit-dispatch dis-body tags
                                                    (tree-for-k20 (linear tagfield-key)
                                                                  (tree tagfield-key))))
                                    dis-body)))
  (write-forms (file "S2Lib.tagfield")
               '("Variant tagfield of baseline/S2Lib.ss (made by edit.ss)."
                 "The cons of T2, T5, T20, M5 and P2 have a parent s2:tagged with the"
                 "tag as field 0 (%crtd); each con build passes the tag first. Their"
                 "tag tables are gone (the runtime takes no rtd with a parent)."
                 "Loaded with S2Dispatch.tagfield*.ss only.")
               (make-module (append lib-b tagfield-bindings)
                            (edited "S2Lib.tagfield"
                                    (rewrite (tagfield-rtds tagged)
                                             (drop-tables tagged-types lib-body))
                                    lib-body)))
  ;; Tag in the rtd: S2Dispatch and S2Lib both change.
  (write-forms (file "S2Dispatch.rtdtag")
               (append (rt-header "rtdtag") (list (rows "rtdtag")))
               (make-module (append dis-b rtdtag-bindings)
                            (edited "S2Dispatch.rtdtag"
                                    (rtdtag-dis
                                     (edit-dispatch dis-body tags (linear rtdtag-key)))
                                    dis-body)))
  (write-forms (file "S2Dispatch.rtdtag-tree")
               (append (rt-header "rtdtag-tree") (list tree-line (rows "rtdtag-tree")))
               (make-module (append dis-b rtdtag-bindings)
                            (edited "S2Dispatch.rtdtag-tree"
                                    (rtdtag-dis
                                     (edit-dispatch dis-body tags
                                                    (tree-for-k20 (linear rtdtag-key)
                                                                  (tree rtdtag-key))))
                                    dis-body)))
  (write-forms (file "S2Lib.rtdtag")
               '("Variant rtdtag of baseline/S2Lib.ss (made by edit.ss)."
                 "Every con rtd is a %xrtd that holds its tag (see S2Dispatch.rtdtag)."
                 "The tag tables stay: the runtime takes these rtds (sealed, no"
                 "parent). Loaded with S2Dispatch.rtdtag*.ss only.")
               (make-module (append lib-b rtdtag-bindings)
                            (edited "S2Lib.rtdtag" (rewrite (rtdtag-rtds tags) lib-body)
                                    lib-body)))
  ;; Parent-rtd tree: S2Dispatch and S2Lib both change, T20 only.
  (write-forms (file "S2Dispatch.parenttree")
               (list "Variant parenttree of baseline/S2Dispatch.ss (made by edit.ss)."
                     "T20's con rtds have field-less, non-sealed parents that form a"
                     "balanced tree (%ptree); a K = 20 record part is a tree of"
                     "(record? S NODE) tests. Documented API, objects unchanged, but"
                     "a con rtd with a parent is against spec 8.1 / D200. Other parts"
                     "as the baseline. Needs S2Lib.parenttree.ss."
                     (rows "parenttree"))
               (make-module (append dis-b (list ptree-binding))
                            (edited "S2Dispatch.parenttree"
                                    (rewrite (ptree-rtds t20 20)
                                             (edit-dispatch dis-body tags ptree-dispatch))
                                    dis-body)))
  (write-forms (file "S2Lib.parenttree")
               '("Variant parenttree of baseline/S2Lib.ss (made by edit.ss)."
                 "T20's con rtds get parents (%ptree con), see S2Dispatch.parenttree."
                 "T20's tag table is gone: the runtime takes no rtd with a parent."
                 "Loaded with S2Dispatch.parenttree.ss only.")
               (make-module (append lib-b (list ptree-binding))
                            (edited "S2Lib.parenttree"
                                    (rewrite (ptree-rtds t20 20)
                                             (drop-tables '(main:S2Lib.T20) lib-body))
                                    lib-body)))
  ;; Forcing
  (force-variant "S2Force.noforce"
    '("Variant noforce of baseline/S2Force.ss (made by edit.ss)."
      "goValue: (whnf x) is gone, x is used as it is (a known value)."
      "Rows: s2.force.value.noforce.")
    '("main:S2Force.goValue") noforce '())
  (force-variant "S2Force.direct"
    '("Variant direct of baseline/S2Force.ss (made by edit.ss)."
      "goCheap: no thunk, (main:S2Lib.add1 acc) is called (what strictness"
      "would give)."
      "Rows: s2.force.cheap-thunk.direct.")
    '("main:S2Force.goCheap") direct '())
  (force-variant "S2Force.alloc-only"
    '("Variant alloc-only of baseline/S2Force.ss (made by edit.ss)."
      "goCheap: the thunk is built and stored in %sink (else cp0 drops it),"
      "never forced; add1 is called directly."
      "Rows: s2.force.cheap-thunk.alloc-only.")
    '("main:S2Force.goCheap") alloc-only '((define %sink #f)))
  (force-variant "S2Force.plain"
    '("Variant plain of baseline/S2Force.ss (made by edit.ss)."
      "goFieldwb, goFieldwbT: the field is used as read, no write-back test"
      "(a strict field). goFieldwbT forces t when it builds the Box, as a"
      "strict field would."
      "Rows: s2.force.field-wb*.plain.")
    '("main:S2Force.goFieldwb" "main:S2Force.goFieldwbT") plain '())
  (force-variant "S2Force.whnf"
    '("Variant whnf of baseline/S2Force.ss (made by edit.ss)."
      "goFieldwb, goFieldwbT: the field is forced with whnf, never stored back."
      "Rows: s2.force.field-wb*.whnf.")
    '("main:S2Force.goFieldwb" "main:S2Force.goFieldwbT") whnf-only '())
  (write-forms (file "S2Force.unsafe")
               '("Variant unsafe of baseline/S2Force.ss (made by edit.ss)."
                 "Thunk code reads and clears its slots with record-accessor and"
                 "record-mutator on the quoted thunk rtd (%trtd), not the runtime's"
                 "thunkK-sJ: at level 3 they are a bare record-ref/record-set!."
                 "Rows: s2.slot.*.unsafe.")
               (make-module (append for-b (list trtd-binding))
                            (edited "S2Force.unsafe" (rewrite unsafe for-body) for-body)))
  ;; Calls (S06.T01b)
  (let* ([addc (caddr (define-of 'main:S2Lib.addc lib-body))]
         [link (names-with-prefix "main:S2Calls.goLink" cal-body)]
         [pap (append (names-with-prefix "main:S2Calls.goPapI" cal-body)
                      (names-with-prefix "main:S2Calls.goPapM" cal-body))]
         [alias (names-with-prefix "main:S2Calls.goAlias" cal-body)]
         [aliases '(main:S2Calls.inc main:S2Calls.plusOne)]
         ;; ((X . target) ...) and ((X . eta lambda) ...)
         [targets (map (lambda (x) (cons x (alias-target x cal-body))) aliases)]
         [etas (map (lambda (p) (cons (car p) (eta-of (cdr p)))) targets)])
    (define (calls-variant name header defines body)
      (write-forms (file name) header
                   (make-module cal-b (append defines (edited name body cal-body)))))
    (when (or (null? link) (null? pap) (null? alias)) (die "no loops in S2Calls"))
    (calls-variant "S2Calls.cell-same"
      '("Variant cell-same of baseline/S2Calls.ss (made by edit.ss)."
        "goLink: S2Lib's addc copied here as main:S2Calls.addc and called"
        "through that top-level variable (same module)."
        "Rows: s2.link.addc.cell-same.")
      (list `(define main:S2Calls.addc ,addc))
      (edit-defines link cell-same cal-body))
    (calls-variant "S2Calls.known"
      '("Variant known of baseline/S2Calls.ss (made by edit.ss)."
        "goLink: (letrec ([%addc ADDC]) LOOP), ADDC a copy of S2Lib's addc:"
        "Chez calls a known procedure (D78's letrec)."
        "Rows: s2.link.addc.known.")
      '()
      (map (lambda (f)
             (if (and (head? f 'define) (memq (cadr f) link)) ((known addc) f) f))
           cal-body))
    (calls-variant "S2Calls.inlined"
      '("Variant inlined of baseline/S2Calls.ss (made by edit.ss)."
        "goLink: each call of S2Lib's addc is (ADDC X Y), ADDC a copy of its"
        "lambda: cp0 puts the body in the loop (what cross-module inlining"
        "would give)."
        "Rows: s2.link.addc.inlined.")
      '()
      (edit-defines link (inlined addc) cal-body))
    (calls-variant "S2Calls.value"
      '("Variant value of baseline/S2Calls.ss (made by edit.ss)."
        "goPapI, goPapM: the pap of S2Lib's add2 is built at once, as"
        "T01d's lowering would emit: (let ([PARAM ARG]) BODY) with the"
        "thunk code's body, not (make-thunk1 CODE ARG)."
        "Rows: s2.pap.imported.value, s2.pap.map.value.")
      '()
      (edit-defines pap (pap-value cal-body) cal-body))
    (calls-variant "S2Calls.direct"
      '("Variant direct of baseline/S2Calls.ss (made by edit.ss)."
        "goAlias, goAliasP: the alias top is not used; the loop calls"
        "main:S2Lib.add1 (inc) or applies plusOne's lambda (cp0 inlines it)."
        "Rows: s2.alias.*.direct.")
      '()
      (edit-defines alias (alias-call targets) cal-body))
    (calls-variant "S2Calls.eta"
      '("Variant eta of baseline/S2Calls.ss (made by edit.ss)."
        "inc and plusOne are lambdas, not CAFs: inc = (lambda (%x) (A %x)),"
        "A being S2Lib's add1; plusOne = its thunk's lambda. The loops call"
        "them by name (a known arity): what an eta-expanding top-kind or the"
        "M5 simplifier would give."
        "Rows: s2.alias.*.eta.")
      '()
      (map (lambda (f)
             (cond
               [(and (head? f 'define) (assq (cadr f) etas))
                => (lambda (p) `(define ,(car p) ,(cdr p)))]
               [else f]))
           (edit-defines alias (alias-call (map (lambda (x) (cons x x)) aliases))
                         cal-body)))))

(let loop ([args (cdr (command-line))])
  (cond
    [(and (pair? args) (string=? (car args) "--noop-ok") (pair? (cdr args)))
     (set! noop-ok (cons (cadr args) noop-ok))
     (loop (cddr args))]
    [(= (length args) 2) (main (car args) (cadr args))]
    [else (die "usage: edit.ss [--noop-ok NAME]... BASELINE-DIR OUT-DIR")]))
