;;; gen-primops IN OUT: reads GHC's preprocessed primops.txt (IN) and
;;; writes the primop table library (vhc backend primop-table) to OUT.
;;; Run it with make gen-primops. Not in ci: IN is in the boot store.
;;;
;;; A port of GHC 9.14.1's utils/genprimopcode: Lexer.x, Parser.y, the
;;; checks of Syntax.hs and the access ops of AccessOps.hs. The reps
;;; of the primtypes come from GHC.Builtin.Types.Prim. See spec §7.3
;;; "Primop table" and vhc/chr/primops.chr.
;;;
;;; It imports only (chezscheme): it must never need the library it
;;; writes, or a broken table would break the tool that repairs it.
;;; Not checked by vhc-check. With no checker and no (vhc std), it
;;; uses plain lists, pairs, symbols and #f as sentinels.
;;;
;;; Exit status: 0 ok, 1 a parse or check error in IN (or an internal
;;; error), 2 bad usage, IN missing or OUT not writable. Errors look like
;;; "gen-primops: FILE:LINE:COL: message".
(import (chezscheme))

;;; Errors

(define (say msg)
  (display (string-append "gen-primops: " msg "\n") (current-error-port)))

;; The input path, for error messages. Set once by main.
(define current-in (make-parameter "IN"))

;; A parse or check error at line and col of the input: exit 1.
(define (die-at line col msg)
  (say (format "~a:~a:~a: ~a" (current-in) line col msg))
  (exit 1))

;;; Lexer (Lexer.x)

;; kind: a symbol (arrow, lparen, lower, upper, int, string, braces,
;; kw, eof, ...). text: the name, keyword, string or brace contents.
(define-record-type token
  (fields kind text line col)
  (sealed #t))

(define keywords
  '("section" "primop" "pseudoop" "primtype" "with" "defaults" "True" "False"
    "Compare" "GenPrimOp" "fixity" "infix" "infixl" "infixr" "Nothing" "effect"
    "NoEffect" "CanFail" "ThrowsException" "ReadWriteEffect" "defined_bits"
    "can_fail_warning" "DoNotWarnCanFail" "WarnIfEffectIsCanFail"
    "YesWarnCanFail" "vector" "bytearray_access_ops" "addr_access_ops"
    "thats_all_folks" "SCALAR" "VECTOR" "VECTUPLE" "INTVECTUPLE"))

(define (name-char? c)
  (or (char<=? #\a c #\z) (char<=? #\A c #\Z) (char<=? #\0 c #\9)
      (char=? c #\#) (char=? c #\_)))

(define (digit? c) (char<=? #\0 c #\9))

;; Is s in the list of strings xs?
(define (string-member? s xs)
  (exists (lambda (x) (string=? x s)) xs))

;; The pair of alist whose key is the string s, or #f.
(define (string-assoc s alist)
  (assp (lambda (k) (string=? k s)) alist))

;; The kind and length of the punctuation token that starts with the
;; chars c and c2, as a pair, or #f.
(define (punctuation c c2)
  (cond
    [(and (char=? c #\-) (char=? c2 #\>)) '(arrow . 2)]
    [(and (char=? c #\=) (char=? c2 #\>)) '(darrow . 2)]
    [(and (char=? c #\() (char=? c2 #\#)) '(lhash . 2)]
    [(and (char=? c #\#) (char=? c2 #\))) '(rhash . 2)]
    [(assv c '((#\= . equals) (#\, . comma) (#\( . lparen) (#\) . rparen)
               (#\[ . lbrack) (#\] . rbrack) (#\< . langle) (#\> . rangle)))
     => (lambda (p) (cons (cdr p) 1))]
    [else #f]))

;; The tokens of text, in order, ending with an eof token.
(define (lex text)
  (define n (string-length text))
  (define line 1)
  (define col 1)
  (define i 0)
  (define (peek k)
    (if (< (+ i k) n) (string-ref text (+ i k)) #\nul))
  ;; Moves past one char, keeping line and col.
  (define (advance!)
    (if (char=? (string-ref text i) #\newline)
        (begin (set! line (+ line 1)) (set! col 1))
        (set! col (+ col 1)))
    (set! i (+ i 1)))
  (define (advance-n! k)
    (unless (= k 0) (advance!) (advance-n! (- k 1))))
  ;; The next len chars as a token of kind, consumed.
  (define (take-token! kind len)
    (let ([t (make-token kind (substring text i (+ i len)) line col)])
      (advance-n! len)
      t))
  ;; The text from i while pred holds, consumed.
  (define (take-while! pred)
    (let ([start i])
      (let loop ()
        (when (and (< i n) (pred (string-ref text i)))
          (advance!)
          (loop)))
      (substring text start i)))
  ;; After a {: the text up to the matching }, nested braces kept.
  (define (braces! l c)
    (let ([start i])
      (let loop ([depth 1])
        (cond
          [(>= i n) (die-at l c "unclosed {")]
          [(char=? (string-ref text i) #\{) (advance!) (loop (+ depth 1))]
          [(char=? (string-ref text i) #\})
           (if (= depth 1)
               (let ([s (substring text start i)])
                 (advance!)
                 s)
               (begin (advance!) (loop (- depth 1))))]
          [else (advance!) (loop depth)]))))
  (let loop ([acc '()])
    (if (>= i n)
        (reverse (cons (make-token 'eof "" line col) acc))
        (let ([c (peek 0)] [l line] [cl col])
          (cond
            [(char-whitespace? c) (advance!) (loop acc)]
            [(and (char=? c #\-) (char=? (peek 1) #\-))
             (take-while! (lambda (x) (not (char=? x #\newline))))
             (loop acc)]
            [(punctuation c (peek 1))
             => (lambda (k) (loop (cons (take-token! (car k) (cdr k)) acc)))]
            [(char=? c #\{)
             (advance!)
             (let ([s (braces! l cl)])
               (loop (cons (make-token 'braces s l cl) acc)))]
            [(char=? c #\}) (die-at l cl "} with no {")]
            [(char=? c #\")
             (advance!)
             (let ([s (take-while! (lambda (x) (not (char=? x #\"))))])
               (when (>= i n) (die-at l cl "unclosed string"))
               (advance!)
               (loop (cons (make-token 'string s l cl) acc)))]
            [(or (digit? c) (and (char=? c #\-) (digit? (peek 1))))
             (when (char=? c #\-) (advance!))
             (let ([s (take-while! digit?)])
               (loop (cons (make-token 'int
                                       (if (char=? c #\-) (string-append "-" s) s)
                                       l cl)
                           acc)))]
            [(or (char<=? #\a c #\z) (char<=? #\A c #\Z))
             (let ([s (take-while! name-char?)])
               (loop (cons (make-token (cond
                                         [(string-member? s keywords) 'kw]
                                         [(char<=? #\a c #\z) 'lower]
                                         [else 'upper])
                                       s l cl)
                           acc)))]
            [else (die-at l cl (format "unexpected character ~s" c))])))))

;;; Syntax (Syntax.hs)

;; A type. fun: arg -> res, or arg => res when constraint? is #t.
;; app: a tycon (a string: "Int#", "()", "->", "SCALAR", ...) and its
;; args. var: a type variable. utup: an unboxed tuple.
(define-record-type ty-fun (fields arg res constraint?) (sealed #t))
(define-record-type ty-app (fields con args) (sealed #t))
(define-record-type ty-var (fields name) (sealed #t))
(define-record-type ty-utup (fields parts) (sealed #t))

;; An option: name = value. value: #t, #f, a string (braces), a number,
;; or the parsed thing for vector, fixity, effect, defined_bits and
;; can_fail_warning (a list, a symbol, ...).
(define-record-type option (fields name value) (sealed #t))

;; Entries. line and col: where the entry starts, for errors (an
;; access op has its token's).
(define-record-type spec-primop
  (fields con occ category ty opts line col) (sealed #t))
(define-record-type spec-pseudoop (fields occ ty opts line col) (sealed #t))
(define-record-type spec-primtype (fields ty opts line col) (sealed #t))
(define-record-type spec-section (fields title) (sealed #t))

(define (ty=? a b)
  (cond
    [(and (ty-fun? a) (ty-fun? b))
     (and (eq? (ty-fun-constraint? a) (ty-fun-constraint? b))
          (ty=? (ty-fun-arg a) (ty-fun-arg b))
          (ty=? (ty-fun-res a) (ty-fun-res b)))]
    [(and (ty-app? a) (ty-app? b))
     (and (string=? (ty-app-con a) (ty-app-con b))
          (= (length (ty-app-args a)) (length (ty-app-args b)))
          (for-all ty=? (ty-app-args a) (ty-app-args b)))]
    [(and (ty-var? a) (ty-var? b)) (string=? (ty-var-name a) (ty-var-name b))]
    [(and (ty-utup? a) (ty-utup? b))
     (and (= (length (ty-utup-parts a)) (length (ty-utup-parts b)))
          (for-all ty=? (ty-utup-parts a) (ty-utup-parts b)))]
    [else #f]))

;; GHC's flatTys, in two parts. The args of t, each as (type . #t if
;; it is a constraint).
(define (flat-args t)
  (if (ty-fun? t)
      (cons (cons (ty-fun-arg t) (ty-fun-constraint? t)) (flat-args (ty-fun-res t)))
      '()))

;; The result of t.
(define (flat-res t)
  (if (ty-fun? t) (flat-res (ty-fun-res t)) t))

(define (lookup-option name opts)
  (find (lambda (o) (string=? (option-name o) name)) opts))

;; A non-empty vector option: the entry is a SIMD template.
(define (vector-entry? opts)
  (let ([o (lookup-option "vector" opts)])
    (and o (pair? (option-value o)))))

;;; Parser (Parser.y)

;; The parse of tokens (a list): the defaults and the entries, in file
;; order, the access ops expanded in place.
(define (parse tokens)
  (define toks (list->vector tokens))
  (define i 0)
  (define (cur) (vector-ref toks i))
  (define (next) (vector-ref toks (min (+ i 1) (- (vector-length toks) 1))))
  (define (kind) (token-kind (cur)))
  (define (kw? s) (and (eq? (kind) 'kw) (string=? (token-text (cur)) s)))
  (define (fail what)
    (let ([t (cur)])
      (die-at (token-line t) (token-col t)
              (format "expected ~a, got ~a" what
                      (if (eq? (token-kind t) 'eof)
                          "end of file"
                          (format "~s" (token-text t)))))))
  (define (take! k what)
    (unless (eq? (kind) k) (fail what))
    (let ([t (cur)]) (set! i (+ i 1)) t))
  (define (take-kw! s)
    (unless (kw? s) (fail s))
    (set! i (+ i 1)))
  ;; pOptions
  (define (options!)
    (let loop ([acc '()])
      (cond
        [(eq? (kind) 'lower) (loop (cons (plain-option!) acc))]
        [(kw? "vector")
         (set! i (+ i 1)) (take! 'equals "=")
         (loop (cons (make-option "vector" (vector-template!)) acc))]
        [(kw? "fixity")
         (set! i (+ i 1)) (take! 'equals "=")
         (loop (cons (make-option "fixity" (fixity!)) acc))]
        [(kw? "effect")
         (set! i (+ i 1)) (take! 'equals "=")
         (loop (cons (make-option "effect" (one-of! '("NoEffect" "CanFail"
                                                      "ThrowsException"
                                                      "ReadWriteEffect")))
                     acc))]
        [(kw? "defined_bits")
         (set! i (+ i 1)) (take! 'equals "=")
         (loop (cons (make-option "defined_bits"
                                  (if (eq? (kind) 'int)
                                      (string->number (token-text (take! 'int "")))
                                      (one-of! '("Nothing"))))
                     acc))]
        [(kw? "can_fail_warning")
         (set! i (+ i 1)) (take! 'equals "=")
         (loop (cons (make-option "can_fail_warning"
                                  (one-of! '("DoNotWarnCanFail" "WarnIfEffectIsCanFail"
                                             "YesWarnCanFail")))
                     acc))]
        [else (reverse acc)])))
  (define (plain-option!)
    (let ([name (token-text (take! 'lower "an option name"))])
      (take! 'equals "=")
      (make-option name
                   (cond
                     [(kw? "False") (set! i (+ i 1)) #f]
                     [(kw? "True") (set! i (+ i 1)) #t]
                     [(eq? (kind) 'braces) (token-text (take! 'braces ""))]
                     [(eq? (kind) 'int) (string->number (token-text (take! 'int "")))]
                     [else (fail "False, True, {...} or an integer")]))))
  ;; One of the keywords, as a symbol.
  (define (one-of! names)
    (if (and (eq? (kind) 'kw) (string-member? (token-text (cur)) names))
        (let ([s (token-text (cur))]) (set! i (+ i 1)) (string->symbol s))
        (fail (format "one of ~a" names))))
  (define (fixity!)
    (cond
      [(kw? "Nothing") (set! i (+ i 1)) 'nothing]
      [(or (kw? "infix") (kw? "infixl") (kw? "infixr"))
       (let ([dir (token-text (cur))])
         (set! i (+ i 1))
         (cons dir (string->number (token-text (take! 'int "an integer")))))]
      [else (fail "infix, infixl, infixr or Nothing")]))
  ;; pVectorTemplate: [<Con,Rep#,n>, ...], a list of lists. As GHC's
  ;; pVectors, a comma may end the list.
  (define (vector-template!)
    (take! 'lbrack "[")
    (let loop ([acc '()])
      (if (eq? (kind) 'rbrack)
          (begin (set! i (+ i 1)) (reverse acc))
          (let* ([_ (take! 'langle "<")]
                 [a (token-text (take! 'upper "a name"))]
                 [_ (take! 'comma ",")]
                 [b (token-text (take! 'upper "a name"))]
                 [_ (take! 'comma ",")]
                 [n (string->number (token-text (take! 'int "an integer")))]
                 [_ (take! 'rangle ">")]
                 [acc (cons (list a b n) acc)])
            (cond
              [(eq? (kind) 'comma) (set! i (+ i 1)) (loop acc)]
              [else (take! 'rbrack "]") (reverse acc)])))))
  ;; pType
  (define (type!)
    (let ([a (atype!)])
      (cond
        [(eq? (kind) 'arrow) (set! i (+ i 1)) (make-ty-fun a (type!) #f)]
        [(eq? (kind) 'darrow) (set! i (+ i 1)) (make-ty-fun a (type!) #t)]
        [else a])))
  ;; A pTycon here, or #f.
  (define (tycon!)
    (cond
      [(eq? (kind) 'upper) (token-text (take! 'upper ""))]
      [(and (eq? (kind) 'kw)
            (string-member? (token-text (cur))
                            '("SCALAR" "VECTOR" "VECTUPLE" "INTVECTUPLE")))
       (let ([s (token-text (cur))]) (set! i (+ i 1)) s)]
      [(and (eq? (kind) 'lparen) (eq? (token-kind (next)) 'rparen))
       (set! i (+ i 2)) "()"]
      [(and (eq? (kind) 'lparen) (eq? (token-kind (next)) 'arrow))
       (set! i (+ i 2)) (take! 'rparen ")") "->"]
      [else #f]))
  ;; paT
  (define (atype!)
    (cond
      [(eq? (kind) 'lower) (make-ty-var (token-text (take! 'lower "")))]
      [(eq? (kind) 'lhash)
       (set! i (+ i 1))
       (if (eq? (kind) 'rhash)
           (begin (set! i (+ i 1)) (make-ty-utup '()))
           (let loop ([acc (list (type!))])
             (cond
               [(eq? (kind) 'comma) (set! i (+ i 1)) (loop (cons (type!) acc))]
               [else (take! 'rhash "#)") (make-ty-utup (reverse acc))])))]
      [(tycon!) => (lambda (con) (make-ty-app con (type-args!)))]
      [(eq? (kind) 'lparen)
       (set! i (+ i 1))
       (let ([t (type!)])
         (take! 'rparen ")")
         t)]
      [else (fail "a type")]))
  ;; ppTs
  (define (type-args!)
    (let loop ([acc '()])
      (cond
        [(eq? (kind) 'lower)
         (loop (cons (make-ty-var (token-text (take! 'lower ""))) acc))]
        [(eq? (kind) 'lparen)
         (let ([con (tycon!)])
           (unless con (fail "() or (->)"))
           (loop (cons (make-ty-app con '()) acc)))]
        [(tycon!) => (lambda (con) (loop (cons (make-ty-app con '()) acc)))]
        [else (reverse acc)])))
  (define (desc!)
    (when (eq? (kind) 'braces) (set! i (+ i 1))))
  (define (with!)
    (if (kw? "with")
        (begin (set! i (+ i 1)) (options!))
        '()))
  ;; pEntries, consed in reverse.
  (define (entries!)
    (let loop ([acc '()])
      (let ([l (token-line (cur))] [c (token-col (cur))])
        (cond
          [(kw? "primop")
           (set! i (+ i 1))
           (let* ([con (token-text (take! 'upper "a constructor name"))]
                  [occ (token-text (take! 'string "a string"))]
                  [cat (one-of! '("Compare" "GenPrimOp"))]
                  [ty (type!)])
             (desc!)
             (loop (cons (make-spec-primop con occ cat ty (with!) l c) acc)))]
          [(kw? "pseudoop")
           (set! i (+ i 1))
           (let* ([occ (token-text (take! 'string "a string"))]
                  [ty (type!)])
             (desc!)
             (loop (cons (make-spec-pseudoop occ ty (with!) l c) acc)))]
          [(kw? "primtype")
           (set! i (+ i 1))
           (let ([ty (type!)])
             (desc!)
             (loop (cons (make-spec-primtype ty (with!) l c) acc)))]
          [(kw? "section")
           (set! i (+ i 1))
           (let ([title (token-text (take! 'string "a string"))])
             (desc!)
             (loop (cons (make-spec-section title) acc)))]
          [(kw? "bytearray_access_ops")
           (set! i (+ i 1))
           (loop (append (reverse (byte-array-access-ops l c)) acc))]
          [(kw? "addr_access_ops")
           (set! i (+ i 1))
           (loop (append (reverse (addr-access-ops l c)) acc))]
          [else acc]))))
  (take-kw! "defaults")
  (let* ([defaults (options!)]
         [entries (reverse (entries!))])
    (take-kw! "thats_all_folks")
    (take! 'eof "end of file")
    (values defaults entries)))

;;; Access ops (AccessOps.hs)

(define (simple con) (make-ty-app con '()))

;; (name . rep type) of each element type, in GHC's order.
(define element-types
  (append
   (list (cons "Char" (simple "Char#"))
         (cons "WideChar" (simple "Char#"))
         (cons "Int" (simple "Int#"))
         (cons "Word" (simple "Word#"))
         (cons "Addr" (simple "Addr#"))
         (cons "Float" (simple "Float#"))
         (cons "Double" (simple "Double#"))
         (cons "StablePtr" (make-ty-app "StablePtr#" (list (make-ty-var "a")))))
   (apply append
          (map (lambda (n)
                 (list (cons (format "Int~a" n) (simple (format "Int~a#" n)))
                       (cons (format "Word~a" n) (simple (format "Word~a#" n)))))
               '(8 16 32 64)))))

(define unaligned-element-types
  (filter (lambda (e) (not (string-member? (car e) '("Int8" "Word8")))) element-types))

(define (fun-ty . ts)
  (if (null? (cdr ts))
      (car ts)
      (make-ty-fun (car ts) (apply fun-ty (cdr ts)) #f)))

(define state-s (make-ty-app "State#" (list (make-ty-var "s"))))

(define (read-res rep) (fun-ty state-s (make-ty-utup (list state-s rep))))

(define (write-res rep) (fun-ty rep state-s state-s))

(define index-opts (list (make-option "effect" 'CanFail)))

(define rw-opts
  (list (make-option "effect" 'ReadWriteEffect)
        (make-option "can_fail_warning" 'YesWarnCanFail)))

;; The 6 groups of one access op token, in GHC's order. base: the
;; container of index ops, mbase of read and write ops. con-mid is in
;; the constructor (IndexByteArrayOp_Char), name-suffix ends the occ
;; (indexCharArray#). (ua-name verb e) is an unaligned op's occ.
(define (access-ops base mbase con-mid name-suffix ua-name l c)
  (define (op con occ ty opts) (make-spec-primop con occ 'GenPrimOp ty opts l c))
  (define int-ty (simple "Int#"))
  (define (aligned verb con-verb make-ty opts)
    (map (lambda (e)
           (op (string-append con-verb con-mid "_" (car e))
               (string-append verb (car e) name-suffix)
               (make-ty (cdr e)) opts))
         element-types))
  (define (unaligned verb con-verb make-ty opts)
    (map (lambda (e)
           (op (string-append con-verb con-mid "_Word8As" (car e))
               (ua-name verb (car e))
               (make-ty (cdr e)) opts))
         unaligned-element-types))
  (define (index-ty rep) (fun-ty base int-ty rep))
  (define (read-ty rep) (fun-ty mbase int-ty (read-res rep)))
  (define (write-ty rep) (fun-ty mbase int-ty (write-res rep)))
  (append (aligned "index" "Index" index-ty index-opts)
          (unaligned "index" "Index" index-ty index-opts)
          (aligned "read" "Read" read-ty rw-opts)
          (unaligned "read" "Read" read-ty rw-opts)
          (aligned "write" "Write" write-ty rw-opts)
          (unaligned "write" "Write" write-ty rw-opts)))

(define (byte-array-access-ops l c)
  (access-ops (simple "ByteArray#")
              (make-ty-app "MutableByteArray#" (list (make-ty-var "s")))
              "ByteArrayOp" "Array#"
              (lambda (verb e) (string-append verb "Word8ArrayAs" e "#"))
              l c))

(define (addr-access-ops l c)
  (access-ops (simple "Addr#") (simple "Addr#")
              "OffAddrOp" "OffAddr#"
              (lambda (verb e) (string-append verb "Word8OffAddrAs" e "#"))
              l c))

;;; Checks (Syntax.hs sanityTop, sanityPrimOp)

;; GHC's sanityTop and sanityPrimOp: default names unique; a primop's
;; attributes unique and each with a default; a Compare op has type
;; T -> T -> Int#.
(define (check-entries defaults entries)
  (let ([names (map option-name defaults)])
    (unless (= (length names) (length (unique names)))
      (die-at 1 1 (format "non-unique default attribute names: ~s" names)))
    (for-each
     (lambda (e)
       (when (spec-primop? e)
         (let ([ns (map option-name (spec-primop-opts e))]
               [l (spec-primop-line e)]
               [c (spec-primop-col e)])
           (unless (and (= (length ns) (length (unique ns)))
                        (for-all (lambda (x) (string-member? x names)) ns))
             (die-at l c (format "attribute names are non-unique or have no default in ~a"
                                 (spec-primop-con e))))
           (when (eq? (spec-primop-category e) 'Compare)
             (let ([t (spec-primop-ty e)])
               (unless (and (ty-fun? t) (ty-fun? (ty-fun-res t))
                            (not (ty-fun-constraint? t))
                            (not (ty-fun-constraint? (ty-fun-res t)))
                            (ty=? (ty-fun-arg t) (ty-fun-arg (ty-fun-res t)))
                            (ty=? (ty-fun-res (ty-fun-res t)) (simple "Int#")))
                 (die-at l c (format "type of ~a doesn't fit category Compare"
                                     (spec-primop-con e)))))))))
     entries)))

;; The strings of xs without duplicates, first occurrence kept.
(define (unique xs)
  (let loop ([xs xs] [acc '()])
    (cond
      [(null? xs) (reverse acc)]
      [(string-member? (car xs) acc) (loop (cdr xs) acc)]
      [else (loop (cdr xs) (cons (car xs) acc))])))

;;; Reps

;; map, left to right. f may call die-at, so the first bad item is the
;; one reported, whatever Chez's map order.
(define (map-in-order f xs)
  (reverse (fold-left (lambda (acc x) (cons (f x) acc)) '() xs)))

;; GHC's ppTyVar set: the type variables a primop type may use.
(define type-vars
  '("a" "b" "c" "s" "a_levpoly" "b_levpoly" "a_reppoly" "b_reppoly"))

;; GHC's tvsIn: the type variables of t, in order, tycon args included.
(define (type-vars-in t)
  (cond
    [(ty-var? t) (list (ty-var-name t))]
    [(ty-app? t) (apply append (map-in-order type-vars-in (ty-app-args t)))]
    [(ty-fun? t) (append (type-vars-in (ty-fun-arg t)) (type-vars-in (ty-fun-res t)))]
    [else (apply append (map-in-order type-vars-in (ty-utup-parts t)))]))

;; Stops at the first variable of t that ppTyVar doesn't know.
(define (check-type-vars t l c)
  (for-each (lambda (v)
              (unless (string-member? v type-vars)
                (die-at l c (format "unknown type variable ~a" v))))
            (type-vars-in t)))

;; The rep of each tycon, as the name of a table value: "lifted",
;; "int", ... #f: no rep (VECTOR). From GHC.Builtin.Types.Prim. "()"
;; is GHC's unit type.
(define tycon-reps
  (append
   '(("Char#" . "word") ("Int#" . "int") ("Word#" . "word")
     ("Int8#" . "int8") ("Int16#" . "int16") ("Int32#" . "int32") ("Int64#" . "int64")
     ("Word8#" . "word8") ("Word16#" . "word16") ("Word32#" . "word32")
     ("Word64#" . "word64")
     ("Float#" . "float") ("Double#" . "double") ("Addr#" . "addr")
     ("StablePtr#" . "addr")
     ("BCO" . "lifted") ("RealWorld" . "lifted") ("FUN" . "lifted") ("()" . "lifted")
     ("State#" . "zero") ("Proxy#" . "zero")
     ("VECTOR" . #f))
   (map (lambda (s) (cons s "unlifted"))
        '("Array#" "MutableArray#" "SmallArray#" "SmallMutableArray#" "ByteArray#"
          "MutableByteArray#" "MutVar#" "PromptTag#" "TVar#" "MVar#" "ThreadId#"
          "Weak#" "StableName#" "Compact#" "StackSnapshot#"))))

;; A prep, as table text, with mono? #t when it has no poly part.
(define-record-type prep (fields text mono?) (sealed #t))

(define (tycon-rep con l c)
  (let ([p (string-assoc con tycon-reps)])
    (cond
      [(not p) (die-at l c (format "unknown type constructor ~a" con))]
      [(not (cdr p)) (die-at l c (format "~a has no rep" con))]
      [else (cdr p)])))

;; The prep of t. l and c: the entry's position, for errors.
(define (type-prep t l c)
  (cond
    [(ty-var? t)
     (let ([v (ty-var-name t)])
       (cond
         [(string-member? v '("a" "b" "c" "s")) (make-prep "lifted" #t)]
         [(string-member? v '("a_levpoly" "b_levpoly" "a_reppoly" "b_reppoly"))
          (make-prep (string-append (substring v 0 1) "-"
                                    (substring v 2 (string-length v)))
                     #f)]
         [else (die-at l c (format "unknown type variable ~a" v))]))]
    [(ty-app? t) (make-prep (tycon-rep (ty-app-con t) l c) #t)]
    [(ty-fun? t) (make-prep "lifted" #t)]
    [(null? (ty-utup-parts t)) (make-prep "zero" #t)]
    [else
     (let ([ps (map-in-order (lambda (x) (type-prep x l c)) (ty-utup-parts t))])
       (make-prep (string-append
                   (if (for-all prep-mono? ps) "(tuple" "(utup")
                   (apply string-append
                          (map (lambda (p) (string-append " " (prep-text p))) ps))
                   ")")
                  (for-all prep-mono? ps)))]))

;; The preps of the args of t. A constraint is a lifted dictionary.
(define (arg-preps t l c)
  (map-in-order
   (lambda (a)
     (let ([ty (car a)])
       (cond
         [(cdr a) (make-prep "lifted" #t)]
         [(and (ty-utup? ty) (pair? (ty-utup-parts ty)))
          (die-at l c "an unboxed tuple argument with parts")]
         [else (type-prep ty l c)])))
   (flat-args t)))

;;; Output

(define (effect-text sym)
  (case sym
    [(NoEffect) "ir:no_effect"]
    [(CanFail) "ir:can_fail"]
    [(ThrowsException) "ir:throws_exception"]
    [(ReadWriteEffect) "ir:read_write_effect"]
    [else (error 'effect-text "bad effect" sym)]))

;; The value of attribute name: in opts, else in defaults.
(define (attribute name opts defaults l c)
  (let ([o (or (lookup-option name opts) (lookup-option name defaults))])
    (unless o (die-at l c (format "no default for ~a" name)))
    (option-value o)))

(define (flag name opts defaults l c)
  (let ([v (attribute name opts defaults l c)])
    (unless (boolean? v) (die-at l c (format "~a is not True or False" name)))
    v))

(define (string-text s) (call-with-string-output-port (lambda (p) (write s p))))

(define (list-text texts)
  (if (null? texts)
      "'()"
      (apply string-append "(list"
             (append (map (lambda (s) (string-append " " s)) texts) '(")")))))

(define max-line 90)

;; The indent of an entry in its list.
(define indent "     ")

;; The table text of one primop: an op call in its flag wrappers, on
;; one line if it fits. Else broken in up to 3 lines: OCC CON, ARGS,
;; RES EFFECT, the later ones under OCC. The first layout that fits
;; wins, the last one if none does.
(define (primop-text e defaults)
  (let* ([l (spec-primop-line e)]
         [c (spec-primop-col e)]
         [opts (spec-primop-opts e)]
         [t (spec-primop-ty e)]
         [_ (check-type-vars t l c)]
         [ool? (flag "out_of_line" opts defaults l c)]
         [commutable? (flag "commutable" opts defaults l c)]
         [div-like? (flag "div_like" opts defaults l c)]
         [wraps (filter string?
                        (list (and ool? "(out-of-line ")
                              (and commutable? "(commutable ")
                              (and div-like? "(div-like ")))]
         [open (apply string-append wraps)]
         [close (make-string (length wraps) #\))]
         [names (string-append indent open "(op " (string-text (spec-primop-occ e))
                               " " (string-text (spec-primop-con e)))]
         [args (list-text (map prep-text (arg-preps t l c)))]
         [res (prep-text (type-prep (flat-res t) l c))]
         [effect (effect-text (attribute "effect" opts defaults l c))]
         [tail (string-append res " " effect ")" close)]
         [under (make-string (+ (string-length indent) (string-length open) 4) #\space)]
         [layouts
          (list (list (string-append names " " args " " tail))
                (list (string-append names " " args) (string-append under tail))
                (list names (string-append under args " " tail))
                (list names (string-append under args) (string-append under tail)))]
         [fits (find (lambda (ls)
                       (for-all (lambda (s) (<= (string-length s) max-line)) ls))
                     layouts)])
    (join-lines (or fits (list-ref layouts 3)))))

(define (join-lines ls)
  (apply string-append (car ls) (map (lambda (s) (string-append "\n" s)) (cdr ls))))

;; Pseudoop reps that differ from their doc type in primops.txt:
;; (occ args res), as table text. GHC's real types are in MkId
;; (GHC.Types.Id.Make). coerce is coerceId there:
;; forall {r} (a b :: TYPE r). Coercible a b => a -> b. The other 5
;; match MkId: seqId, realWorldPrimId, voidPrimId, nullAddrId,
;; proxyHashId.
(define pseudoop-overrides
  '(("coerce" ("lifted" "a-reppoly") "a-reppoly")))

(define (pseudoop-text e)
  (let* ([l (spec-pseudoop-line e)]
         [c (spec-pseudoop-col e)]
         [t (spec-pseudoop-ty e)]
         [occ (spec-pseudoop-occ e)]
         [_ (check-type-vars t l c)]
         [args (map prep-text (arg-preps t l c))]
         [res (prep-text (type-prep (flat-res t) l c))]
         [over (string-assoc occ pseudoop-overrides)])
    (string-append indent "(pseudo " (string-text occ) " "
                   (list-text (if over (cadr over) args)) " "
                   (if over (caddr over) res) ")")))

(define (primtype-text e)
  (let* ([t (spec-primtype-ty e)]
         [l (spec-primtype-line e)]
         [c (spec-primtype-col e)])
    (unless (and (ty-app? t) (for-all ty-var? (ty-app-args t)))
      (die-at l c "a primtype is a tycon and type variables"))
    (let* ([con (ty-app-con t)]
           [p (or (string-assoc con tycon-reps)
                  (die-at l c (format "unknown type constructor ~a" con)))]
           [params (list-text (map (lambda (v) (string-text (ty-var-name v)))
                                   (ty-app-args t)))])
      (if (cdr p)
          (string-append indent "(ptype " (string-text con) " " params " " (cdr p) ")")
          (string-append indent "(ptype-no-rep " (string-text con) " " params ")")))))

;; Sections of the output: a title and the primop entries under it.
(define-record-type group (fields title entries) (sealed #t))

;; The groups of primops, in order, empty ones dropped. Entries before
;; the first section go in a group titled "(no section)".
(define (primop-groups entries)
  (let loop ([es entries] [title "(no section)"] [cur '()] [acc '()])
    (define (flush)
      (if (null? cur) acc (cons (make-group title (reverse cur)) acc)))
    (cond
      [(null? es) (reverse (flush))]
      [(spec-section? (car es))
       (loop (cdr es) (spec-section-title (car es)) '() (flush))]
      [(spec-primop? (car es)) (loop (cdr es) title (cons (car es) cur) acc)]
      [else (loop (cdr es) title cur acc)])))

(define preamble
  "  (import (chezscheme)
          (vhc std)
          (vhc match)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types ir) ir:)
          (prefix (ychr ground-types primops) p:))

  ;;; Helpers for the entries below

  (define lifted (p:make-mono core:lifted))
  (define unlifted (p:make-mono core:unlifted))
  (define int (p:make-mono core:int))
  (define int8 (p:make-mono core:int8))
  (define int16 (p:make-mono core:int16))
  (define int32 (p:make-mono core:int32))
  (define int64 (p:make-mono core:int64))
  (define word (p:make-mono core:word))
  (define word8 (p:make-mono core:word8))
  (define word16 (p:make-mono core:word16))
  (define word32 (p:make-mono core:word32))
  (define word64 (p:make-mono core:word64))
  (define addr (p:make-mono core:addr))
  (define float (p:make-mono core:float))
  (define double (p:make-mono core:double))
  (define zero (p:make-mono core:zero))
  (define a-levpoly (p:make-levpoly \"a\"))
  (define b-levpoly (p:make-levpoly \"b\"))
  (define a-reppoly (p:make-reppoly \"a\"))
  (define b-reppoly (p:make-reppoly \"b\"))

  ;; The rep of a mono prep. The generator uses tuple only on monos.
  (define (rep-of p)
    (match p
      [(p:mono r) r]
      [(p:levpoly _) (error 'rep-of \"not a mono prep\" p)]
      [(p:reppoly _) (error 'rep-of \"not a mono prep\" p)]
      [(p:utup _) (error 'rep-of \"not a mono prep\" p)]))

  ;; An unboxed tuple with no poly part.
  (define (tuple . parts) (p:make-mono (core:make-tuple (map rep-of parts))))

  ;; An unboxed tuple with a poly part.
  (define (utup . parts) (p:make-utup parts))

  ;; A primop with all flags off. The arity is the number of args.
  (define (op occ con args res effect)
    (p:make-primop occ con (length args) args res effect #f #f #f))

  (define (out-of-line x) (p:primop-with-out_of_line x #t))
  (define (commutable x) (p:primop-with-commutable x #t))
  (define (div-like x) (p:primop-with-div_like x #t))

  (define (pseudo occ args res) (p:make-pseudoop occ (length args) args res))

  (define (ptype name params rep) (p:make-primtype name params (some (rep-of rep))))
  (define (ptype-no-rep name params) (p:make-primtype name params none))
")

;; The whole library text. skipped: the number of vector primops.
(define (table-text defaults entries skipped)
  (let* ([groups (primop-groups entries)]
         [prims (filter spec-primop? entries)]
         [pseudos (filter spec-pseudoop? entries)]
         [ptypes (filter spec-primtype? entries)]
         [names (map (lambda (k) (format "primops-~a" (+ k 1))) (iota (length groups)))])
    (call-with-string-output-port
     (lambda (p)
       (define (line! s) (display s p) (newline p))
       (line! ";;; The primop table: GHC's primops, pseudoops and primtypes.")
       (line! ";;; Generated by tools/gen-primops.ss from primops.txt. Do not edit:")
       (line! ";;; run make gen-primops. See spec §7.3 \"Primop table\".")
       (line! (format (string-append ";;; ~a primops, ~a pseudoops, ~a primtypes."
                                     " Vector primops skipped: ~a.")
                      (length prims) (length pseudos) (length ptypes) skipped))
       (line! "(library (vhc backend primop-table)")
       (line! "  (export primop-entries pseudoop-entries primtype-entries)")
       (display preamble p)
       (for-each
        (lambda (g name)
          (newline p)
          (line! (string-append "  ;;; " (group-title g)))
          (newline p)
          (line! (string-append "  (define " name))
          (display "    (list" p)
          (for-each (lambda (e) (newline p) (display (primop-text e defaults) p))
                    (group-entries g))
          (line! "))"))
        groups names)
       (newline p)
       (line! "  ;;; All entries, in file order")
       (newline p)
       (line! "  ;; The primops.")
       (line! "  (define primop-entries")
       (display "    (append" p)
       (for-each (lambda (name) (newline p) (display (string-append "     " name) p))
                 names)
       (line! "))")
       (newline p)
       (line! "  ;; The pseudoops.")
       (line! "  (define pseudoop-entries")
       (display "    (list" p)
       (for-each (lambda (e) (newline p) (display (pseudoop-text e) p)) pseudos)
       (line! "))")
       (newline p)
       (line! "  ;; The primtypes.")
       (line! "  (define primtype-entries")
       (display "    (list" p)
       (for-each (lambda (e) (newline p) (display (primtype-text e) p)) ptypes)
       (line! ")))")))))

;; The entries without the vector primops, and how many were dropped.
;; Checks that occ names are unique among the primops and pseudoops.
(define (keep-entries entries)
  (let* ([kept (filter (lambda (e)
                         (not (and (spec-primop? e)
                                   (vector-entry? (spec-primop-opts e)))))
                       entries)]
         [seen (make-hashtable string-hash string=?)])
    (for-each
     (lambda (e)
       (let-values ([(occ l c)
                     (cond
                       [(spec-primop? e)
                        (values (spec-primop-occ e) (spec-primop-line e)
                                (spec-primop-col e))]
                       [(spec-pseudoop? e)
                        (values (spec-pseudoop-occ e) (spec-pseudoop-line e)
                                (spec-pseudoop-col e))]
                       [else (values #f 0 0)])])
         (when occ
           (when (hashtable-contains? seen occ)
             (die-at l c (format "duplicate occ name ~a" occ)))
           (hashtable-set! seen occ #t))))
     kept)
    (values kept (- (length entries) (length kept)))))

;;; Main

(define (read-text path)
  (call-with-port
   (open-file-input-port path (file-options) (buffer-mode block)
                         (make-transcoder (utf-8-codec) (eol-style none)))
   get-string-all))

(define (write-text! path text)
  (call-with-port
   (open-file-output-port path (file-options no-fail) (buffer-mode block)
                          (make-transcoder (utf-8-codec) (eol-style lf)))
   (lambda (p) (put-string p text))))

(define (main args)
  (unless (= (length args) 2)
    (say "usage: gen-primops IN OUT")
    (exit 2))
  (let ([in (car args)] [out (cadr args)])
    (unless (file-exists? in)
      (say (format "~a: no such file" in))
      (exit 2))
    (parameterize ([current-in in])
      (let ([text (guard (c [(i/o-error? c)
                             (say (format "~a: can't read" in))
                             (exit 2)])
                    (read-text in))])
        (let-values ([(defaults entries) (parse (lex text))])
          (check-entries defaults entries)
          (let-values ([(kept skipped) (keep-entries entries)])
            (let ([table (table-text defaults kept skipped)])
              (guard (c [(i/o-error? c)
                         (say (format "~a: can't write" out))
                         (exit 2)])
                (write-text! out table)))))))))

;; c as text, for the internal error message.
(define (condition-text c)
  (call-with-string-output-port
   (lambda (p) (if (condition? c) (display-condition c p) (write c p)))))

;; An internal error (a bug here) exits 1 too, with a gen-primops: line.
(guard (c [else (say (string-append "internal error: " (condition-text c)))
                (exit 1)])
  (main (cdr (command-line))))
