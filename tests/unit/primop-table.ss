;;; The primop table: the schema (vhc/chr/primops.chr), the committed
;;; library (vhc backend primop-table) through (vhc backend primops),
;;; and tools/gen-primops.ss on a small fixture.
;;;
;;; Gated on VHC_PRIMOPS_TXT (make passes $(PRIMOPS_TXT)): when that
;;; file exists, regenerating from it gives the committed table byte
;;; for byte, and, when genprimopcode is next to it (the boot store's
;;; gen/genprimopcode/genprimopcode), every non-vector primop matches
;;; GHC's own output: occ name, arity, arg and result reps, effect,
;;; out_of_line, commutable.
(import (chezscheme) (tests harness) (tests unit-util)
        (vhc backend primops)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types ir) ir:)
        (prefix (ychr ground-types primops) p:))

(define work "build/test-primop-table")

(system (string-append "rm -rf " work " && mkdir -p " work))

;;; The schema

(define schema
  (call-with-input-file "build/gen/ychr/ground-types/primops.schema.scm" read))

(define types
  (filter (lambda (x) (and (pair? x) (eq? (car x) 'type))) (cddr schema)))

(define (type-constructors t)
  (filter (lambda (x) (and (pair? x) (eq? (car x) 'constructor))) (cdddr t)))

(check-equal! "primops header"
              '(ychr-schema 2 (module primops) (library (ychr ground-types primops)))
              (list (car schema) (cadr schema) (caddr schema) (cadddr schema)))

(check-equal! "primops types and constructors"
              '((prep mono levpoly reppoly utup)
                (primop primop)
                (pseudoop pseudoop)
                (primtype primtype))
              (map (lambda (t) (cons (cadr t) (map cadr (type-constructors t)))) types))

(check-equal! "primop fields"
              '((occ string) (con string) (arity int) (args (list primops:prep))
                (res primops:prep) (effect ir:effect) (out_of_line bool)
                (commutable bool) (div_like bool))
              (map (lambda (f) (list (cadr f) (caddr f)))
                   (cddddr (car (type-constructors (cadr types))))))

(check-equal! "primtype rep is an opt"
              '(field rep (scheme:opt core:rep))
              (list-head (list-ref (car (type-constructors (cadddr types))) 6) 3))

;;; Reps as s-expressions, to compare

(define rep-names
  (list (cons core:lifted? 'lifted) (cons core:unlifted? 'unlifted)
        (cons core:int? 'int) (cons core:int8? 'int8) (cons core:int16? 'int16)
        (cons core:int32? 'int32) (cons core:int64? 'int64)
        (cons core:word? 'word) (cons core:word8? 'word8) (cons core:word16? 'word16)
        (cons core:word32? 'word32) (cons core:word64? 'word64)
        (cons core:addr? 'addr) (cons core:float? 'float) (cons core:double? 'double)
        (cons core:zero? 'zero)))

(define (rep->sexp r)
  (cond
    [(core:tuple? r) (cons 'tuple (map rep->sexp (core:tuple-reps r)))]
    [(find (lambda (p) ((car p) r)) rep-names) => cdr]
    [else (list 'bad r)]))

(define (prep->sexp x)
  (cond
    [(p:mono? x) (rep->sexp (p:mono-rep x))]
    [(p:levpoly? x) (list 'levpoly (p:levpoly-tv x))]
    [(p:reppoly? x) (list 'reppoly (p:reppoly-tv x))]
    [(p:utup? x) (cons 'utup (map prep->sexp (p:utup-parts x)))]
    [else (list 'bad x)]))

(define (effect-name e)
  (cond
    [(ir:no_effect? e) "NoEffect"]
    [(ir:can_fail? e) "CanFail"]
    [(ir:throws_exception? e) "ThrowsException"]
    [(ir:read_write_effect? e) "ReadWriteEffect"]
    [else "bad"]))

(define (the-primop name)
  (or (lookup-primop name) (error 'the-primop "no primop" name)))

;; (args res effect) of a primop, as s-expressions.
(define (signature name)
  (let ([op (the-primop name)])
    (list (map prep->sexp (p:primop-args op))
          (prep->sexp (p:primop-res op))
          (effect-name (p:primop-effect op)))))

;; (out_of_line commutable div_like) of a primop.
(define (flags name)
  (let ([op (the-primop name)])
    (list (p:primop-out_of_line op) (p:primop-commutable op) (p:primop-div_like op))))

;;; Counts and names

(check-equal! "735 primops" 735 (length all-primops))
(check-equal! "6 pseudoops" 6 (length all-pseudoops))
(check-equal! "36 primtypes" 36 (length all-primtypes))

(define (dups names)
  (let ([seen (make-hashtable string-hash string=?)])
    (filter (lambda (n)
              (let ([d (hashtable-contains? seen n)])
                (hashtable-set! seen n #t)
                d))
            names)))

(check-equal! "occ names unique" '()
              (dups (append (map p:primop-occ all-primops)
                            (map p:pseudoop-occ all-pseudoops))))
(check-equal! "con names unique" '() (dups (map p:primop-con all-primops)))
(check-equal! "primtype names unique" '() (dups (map p:primtype-name all-primtypes)))

(check-equal! "no plus#" #f (lookup-primop "plus#"))
(check-equal! "no vector primop" #f (lookup-primop "plusInt8X16#"))
(check-equal! "no primop named seq" #f (lookup-primop "seq"))
(check-equal! "every primop found by its name" '()
              (filter (lambda (op)
                        (let ([x (lookup-primop (p:primop-occ op))])
                          (not (and x (eq? x op)))))
                      all-primops))

(check-equal! "arity is the number of args" '()
              (map p:primop-occ
                   (filter (lambda (op) (not (= (p:primop-arity op)
                                                (length (p:primop-args op)))))
                           all-primops)))

;; A utup has a poly part; no arg is a tuple. See Note [Canonical
;; prep] in vhc/chr/primops.chr.
(define (poly? x)
  (or (p:levpoly? x) (p:reppoly? x)
      (and (p:utup? x) (exists poly? (p:utup-parts x)))))

(define (canonical? x)
  (cond
    [(p:utup? x) (and (exists poly? (p:utup-parts x))
                      (for-all canonical? (p:utup-parts x)))]
    [else #t]))

(check-equal! "preps are canonical" '()
              (map p:primop-occ
                   (filter (lambda (op)
                             (not (and (canonical? (p:primop-res op))
                                       (for-all canonical? (p:primop-args op)))))
                           all-primops)))

(check-equal! "no tuple arg" '()
              (map p:primop-occ
                   (filter (lambda (op)
                             (exists (lambda (a) (or (p:utup? a)
                                                     (and (p:mono? a)
                                                          (core:tuple? (p:mono-rep a)))))
                                     (p:primop-args op)))
                           all-primops)))

;; codegen's Note [Prims]: a primop arg is a mono rep or one levpoly
;; value, so dropping the mono zeros is the whole arg rule.
(check-equal! "no reppoly or utup arg" '()
              (map p:primop-occ
                   (filter (lambda (op)
                             (exists (lambda (a) (or (p:reppoly? a) (p:utup? a)))
                                     (p:primop-args op)))
                           all-primops)))

;;; Known entries

(check-equal! "+#" '(((int int) int "NoEffect") (#f #t #f))
              (list (signature "+#") (flags "+#")))
(check-equal! "quotInt#" '(((int int) int "CanFail") (#f #f #t))
              (list (signature "quotInt#") (flags "quotInt#")))
(check-equal! "quotRemInt#" '((int int) (tuple int int) "CanFail")
              (signature "quotRemInt#"))
(check-equal! "tagToEnum#" '(1 ((int) lifted "CanFail"))
              (list (p:primop-arity (the-primop "tagToEnum#")) (signature "tagToEnum#")))
(check-equal! "newByteArray#"
              '(((int zero) (tuple zero unlifted) "ReadWriteEffect") (#t #f #f))
              (list (signature "newByteArray#") (flags "newByteArray#")))
(check-equal! "indexCharOffAddr#" '((addr int) word "CanFail")
              (signature "indexCharOffAddr#"))
(check-equal! "indexCharOffAddr# con" "IndexOffAddrOp_Char"
              (p:primop-con (the-primop "indexCharOffAddr#")))
(check-equal! "writeCharArray#" '(4 ((unlifted int word zero) zero "ReadWriteEffect"))
              (list (p:primop-arity (the-primop "writeCharArray#"))
                    (signature "writeCharArray#")))
(check-equal! "dataToTagSmall#" '(((levpoly "a")) int "ThrowsException")
              (signature "dataToTagSmall#"))
(check-equal! "newMutVar#"
              '(((levpoly "a") zero) (tuple zero unlifted) "ReadWriteEffect")
              (signature "newMutVar#"))
(check-equal! "readArray#"
              '((unlifted int zero) (utup zero (levpoly "a")) "ReadWriteEffect")
              (signature "readArray#"))
(check-equal! "catch#"
              '(3 ((lifted lifted zero) (utup zero (reppoly "a")) "ReadWriteEffect"))
              (list (p:primop-arity (the-primop "catch#")) (signature "catch#")))
(check-equal! "raiseDivZero#" '((zero) (reppoly "b") "ThrowsException")
              (signature "raiseDivZero#"))
(check-equal! "reallyUnsafePtrEquality#" '(((levpoly "a") (levpoly "b")) int "CanFail")
              (signature "reallyUnsafePtrEquality#"))
(check-equal! "indexArray# 1-tuple" '((unlifted int) (utup (levpoly "a")) "CanFail")
              (signature "indexArray#"))
(check-equal! "==## Compare" '((double double) int "NoEffect") (signature "==##"))

;;; Pseudoops

(define (pseudo name)
  (let ([x (or (lookup-pseudoop name) (error 'pseudo "no pseudoop" name))])
    (list (p:pseudoop-arity x) (map prep->sexp (p:pseudoop-args x))
          (prep->sexp (p:pseudoop-res x)))))

(check-equal! "pseudoop names"
              '("nullAddr#" "realWorld#" "void#" "proxy#" "seq" "coerce")
              (map p:pseudoop-occ all-pseudoops))
(check-equal! "seq" '(2 (lifted (reppoly "b")) (reppoly "b")) (pseudo "seq"))
(check-equal! "realWorld#" '(0 () zero) (pseudo "realWorld#"))
(check-equal! "nullAddr#" '(0 () addr) (pseudo "nullAddr#"))
(check-equal! "coerce, from MkId" '(2 (lifted (reppoly "a")) (reppoly "a"))
              (pseudo "coerce"))
(check-equal! "proxy#" '(0 () zero) (pseudo "proxy#"))
(check-equal! "void#" '(0 () zero) (pseudo "void#"))

;;; Primtypes

(define (ptype name)
  (let ([x (or (lookup-primtype name) (error 'ptype "no primtype" name))])
    (list (p:primtype-params x)
          (let ([r (p:primtype-rep x)]) (if r (rep->sexp r) 'none)))))

(check-equal! "all primtypes, params and reps"
              '(("Char#" () word) ("Int8#" () int8) ("Word8#" () word8)
                ("Int16#" () int16) ("Word16#" () word16) ("Int32#" () int32)
                ("Word32#" () word32) ("Int64#" () int64) ("Word64#" () word64)
                ("Int#" () int) ("Word#" () word) ("Double#" () double)
                ("Float#" () float) ("Array#" ("a") unlifted)
                ("MutableArray#" ("s" "a") unlifted) ("SmallArray#" ("a") unlifted)
                ("SmallMutableArray#" ("s" "a") unlifted) ("ByteArray#" () unlifted)
                ("MutableByteArray#" ("s") unlifted) ("Addr#" () addr)
                ("MutVar#" ("s" "a") unlifted) ("PromptTag#" ("a") unlifted)
                ("TVar#" ("s" "a") unlifted) ("MVar#" ("s" "a") unlifted)
                ("State#" ("s") zero) ("RealWorld" () lifted) ("ThreadId#" () unlifted)
                ("Weak#" ("b") unlifted) ("StablePtr#" ("a") addr)
                ("StableName#" ("a") unlifted) ("Compact#" () unlifted)
                ("BCO" () lifted) ("FUN" ("m" "a" "b") lifted) ("Proxy#" ("a") zero)
                ("StackSnapshot#" () unlifted) ("VECTOR" () none))
              (map (lambda (x) (cons (p:primtype-name x) (ptype (p:primtype-name x))))
                   all-primtypes))
(check-equal! "no Int primtype" #f (lookup-primtype "Int"))

;;; M2 coverage: the primops that the Core of the 11 primitive modules
;;; names (their extid ... primop lines), and /=##.

(define m2-primops
  '("+#" "-#" "/=#" "<#" "<##" "<=#" "<=##" "==#" "==##" ">#" ">##" ">=#" ">=##"
    "/=##" "and#" "and64#" "andI#" "andWord16#" "andWord32#" "andWord8#" "chr#"
    "dataToTagSmall#" "eqAddr#" "eqChar#" "eqFloat#" "eqWord#" "eqWord64#"
    "geChar#" "geFloat#" "geWord#" "gtChar#" "gtFloat#" "gtInt16#" "gtInt32#"
    "gtInt8#" "gtWord#" "gtWord64#" "indexCharOffAddr#" "int16ToInt#"
    "int16ToWord16#" "int2Word#" "int32ToInt#" "int32ToWord32#" "int64ToInt#"
    "int64ToWord64#" "int8ToInt#" "int8ToWord8#" "intToInt16#" "intToInt32#"
    "intToInt64#" "intToInt8#" "leChar#" "leFloat#" "leWord#" "ltChar#" "ltFloat#"
    "ltInt16#" "ltInt32#" "ltInt8#" "ltWord#" "ltWord64#" "neChar#" "neInt16#"
    "neInt32#" "neInt8#" "newByteArray#" "neWord#"
    "notI#" "notWord16#" "notWord32#" "notWord8#" "or#" "or64#" "ord#" "orI#"
    "orWord16#" "orWord32#" "orWord8#" "plusAddr#" "plusInt16#" "plusInt32#"
    "plusInt8#" "quotInt#" "quotInt16#" "quotInt32#" "quotInt8#" "quotRemInt#"
    "quotRemInt16#" "quotRemInt32#" "quotRemInt8#" "raiseDivZero#" "raiseOverflow#"
    "raiseUnderflow#" "reallyUnsafePtrEquality#" "remInt#" "remInt16#" "remInt32#"
    "remInt8#" "subInt16#" "subInt32#" "subInt8#" "tagToEnum#" "uncheckedIShiftL#"
    "word16ToInt16#" "word16ToWord#" "word2Int#" "word32ToInt32#" "word32ToWord#"
    "word64ToInt64#" "word64ToWord#" "word8ToInt8#" "word8ToWord#" "wordToWord64#"
    "writeCharArray#" "xor#" "xor64#"))

(check-equal! "M2 primop list" 116 (length m2-primops))
(check-equal! "M2 primops present" '()
              (filter (lambda (n) (not (lookup-primop n))) m2-primops))

;;; Predicates

(check-equal! "ok-to-discard"
              '(#t #t #f #f)
              (map (lambda (n) (primop-ok-to-discard? (the-primop n)))
                   '("+#" "quotInt#" "raiseDivZero#" "newByteArray#")))
(check-equal! "ok-for-speculation"
              '(#t #f #f #f)
              (map (lambda (n) (primop-ok-for-speculation? (the-primop n)))
                   '("+#" "quotInt#" "newByteArray#" "decodeDouble_2Int#")))
(check! "decodeDouble_2Int# is NoEffect, out of line"
        (and (ir:no_effect? (p:primop-effect (the-primop "decodeDouble_2Int#")))
             (p:primop-out_of_line (the-primop "decodeDouble_2Int#"))))
(check-equal! "prep-rep" (list 'int #f)
              (list (rep->sexp (prep-rep (p:make-mono core:int)))
                    (prep-rep (p:make-levpoly "a"))))

;;; The generator

(define (gen in out)
  (run-capture (string-append (scheme-bin) " --program tools/gen-primops.ss "
                              in " " out)))

(define (slurp-bytes path)
  (call-with-port (open-file-input-port path) get-bytevector-all))

(let-values ([(status out err) (gen "tests/unit/data/primops-mini.txt"
                                    (string-append work "/mini.sls"))])
  (check-equal! "mini: status 0" 0 status)
  (check-equal! "mini: no stderr" "" err)
  (check! "mini: output is the golden"
          (equal? (slurp-bytes "tests/unit/data/primops-mini.expected")
                  (slurp-bytes (string-append work "/mini.sls")))))

;; Writes text to work/name and runs the generator on it.
(define (gen-text name text)
  (let ([path (string-append work "/" name)])
    (call-with-output-file path (lambda (p) (display text p)) 'replace)
    (gen path (string-append work "/out.sls"))))

(define mini-defaults
  (string-append "defaults\n   effect = NoEffect\n   out_of_line = False\n"
                 "   commutable = False\n   div_like = False\n"))

;; Runs the generator on mini-defaults, then body, then the end.
(define (gen-entries name body)
  (gen-text name (string-append mini-defaults body "thats_all_folks\n")))

(let-values ([(status out err)
              (gen-entries "bad-tycon.txt"
                           "\nprimop FooOp \"foo#\" GenPrimOp\n   Foo# -> Int#\n")])
  (check-equal! "unknown tycon: status 1" 1 status)
  (check! "unknown tycon: message with its line"
          (contains? err "bad-tycon.txt:7:1: unknown type constructor Foo#")))

(let-values ([(status out err)
              (gen-entries "bad-var.txt" "primop FooOp \"foo#\" GenPrimOp x -> Int#\n")])
  (check-equal! "unknown type variable: status 1" 1 status)
  (check! "unknown type variable: message" (contains? err "unknown type variable x")))

(let-values ([(status out err)
              (gen-entries "bad-var-arg.txt"
                           (string-append "primtype MutVar# s a\n"
                                          "primop FooOp \"foo#\" GenPrimOp\n"
                                          "   MutVar# s x -> Int#\n"))])
  (check-equal! "unknown variable in a tycon arg: status 1" 1 status)
  (check! "unknown variable in a tycon arg: message"
          (contains? err "bad-var-arg.txt:7:1: unknown type variable x")))

(let-values ([(status out err)
              (gen-entries "bad-syntax.txt" "primop FooOp foo GenPrimOp Int#\n")])
  (check-equal! "parse error: status 1" 1 status)
  (check! "parse error: position"
          (contains? err "bad-syntax.txt:6:14: expected a string")))

(let-values ([(status out err)
              (gen-entries "bad-attr.txt"
                           (string-append "primop FooOp \"foo#\" GenPrimOp Int#\n"
                                          "   with cheap = True\n"))])
  (check-equal! "attr with no default: status 1" 1 status)
  (check! "attr with no default: message" (contains? err "have no default in FooOp")))

(let-values ([(status out err)
              (gen-entries "bad-compare.txt"
                           "primop FooOp \"foo#\" Compare Int# -> Word# -> Int#\n")])
  (check-equal! "bad Compare: status 1" 1 status)
  (check! "bad Compare: message" (contains? err "doesn't fit category Compare")))

(let-values ([(status out err)
              (gen-entries "bad-dup.txt"
                           (string-append "primop FooOp \"foo#\" GenPrimOp Int#\n"
                                          "pseudoop \"foo#\" Int#\n"))])
  (check-equal! "duplicate occ: status 1" 1 status)
  (check! "duplicate occ: message" (contains? err "duplicate occ name foo#")))

(let-values ([(status out err) (gen (string-append work "/missing.txt")
                                    (string-append work "/out.sls"))])
  (check-equal! "missing input: status 2" 2 status)
  (check! "missing input: message" (contains? err "missing.txt: no such file")))

(let-values ([(status out err)
              (run-capture (string-append (scheme-bin)
                                          " --program tools/gen-primops.ss x"))])
  (check-equal! "bad usage: status 2" 2 status)
  (check! "bad usage: message" (contains? err "usage: gen-primops IN OUT")))

;;; Gated: the boot store's primops.txt and genprimopcode

(define primops-txt (or (getenv "VHC_PRIMOPS_TXT") ""))

(define (dirname path)
  (let loop ([i (- (string-length path) 1)])
    (cond
      [(< i 0) "."]
      [(char=? (string-ref path i) #\/) (substring path 0 i)]
      [else (loop (- i 1))])))

;; The lines of genprimopcode's output for flag, run on primops-txt.
(define (oracle-lines bin flag)
  (let-values ([(status out err)
                (run-capture (string-append "timeout 120 " bin " " flag
                                            " < " primops-txt))])
    (unless (= status 0) (error 'oracle-lines "genprimopcode failed" flag status err))
    (split-lines out)))

(define (after str prefix)
  (and (starts-with? str prefix)
       (substring str (string-length prefix) (string-length str))))

(define (index-of str ch)
  (let loop ([i 0])
    (cond
      [(= i (string-length str)) i]
      [(char=? (string-ref str i) ch) i]
      [else (loop (+ i 1))])))

;; "fn CON = VALUE" lines as (CON . VALUE), and the default from
;; "fn _thisOp = VALUE". Vector lines, "fn (CON _ _ _) = ...", are
;; dropped.
(define (switch-table lines fn)
  (let loop ([ls lines] [acc '()] [default #f])
    (cond
      [(null? ls) (values (reverse acc) default)]
      [(after (car ls) (string-append fn " ")) =>
       (lambda (rest)
         (let* ([i (index-of rest #\space)]
                [con (substring rest 0 i)]
                [value (after (substring rest i (string-length rest)) " = ")])
           (cond
             [(not value) (loop (cdr ls) acc default)]
             [(string=? con "_thisOp") (loop (cdr ls) acc value)]
             [(char=? (string-ref con 0) #\() (loop (cdr ls) acc default)]
             [else (loop (cdr ls) (cons (cons con value) acc) default)])))]
      [else (loop (cdr ls) acc default)])))

;;; GHC's types as printed by --primop-primop-info (ppType in
;;; genprimopcode's Main.hs), read back as reps.

;; The tokens of s: names, and ( ) [ ] , as strings.
(define (hs-tokens s)
  (let loop ([cs (string->list s)] [cur '()] [acc '()])
    (define (flush) (if (null? cur) acc (cons (list->string (reverse cur)) acc)))
    (cond
      [(null? cs) (reverse (flush))]
      [(memv (car cs) '(#\( #\) #\[ #\] #\,))
       (loop (cdr cs) '() (cons (string (car cs)) (flush)))]
      [(char-whitespace? (car cs)) (loop (cdr cs) '() (flush))]
      [else (loop (cdr cs) (cons (car cs) cur) acc)])))

;; Parses the tokens: an expr is atoms side by side; an atom is a name,
;; (expr) or [expr, ...]. A name is a string, an application
;; (app ATOM ...), a list (lst EXPR ...). Returns the atoms of the
;; top level.
(define (hs-parse toks)
  (define (atoms! k)
    (let loop ([acc '()])
      (if (or (null? toks) (member (car toks) '(")" "]" ",")))
          (k (reverse acc))
          (loop (cons (atom!) acc)))))
  (define (expr!)
    (atoms! (lambda (as) (if (= (length as) 1) (car as) (cons 'app as)))))
  (define (take!) (let ([t (car toks)]) (set! toks (cdr toks)) t))
  (define (atom!)
    (let ([t (take!)])
      (cond
        [(string=? t "(") (let ([e (expr!)]) (take!) e)]
        [(string=? t "[")
         (if (string=? (car toks) "]")
             (begin (take!) '(lst))
             (let loop ([acc (list (expr!))])
               (if (string=? (take!) ",")
                   (loop (cons (expr!) acc))
                   (cons 'lst (reverse acc)))))]
        [else t])))
  (atoms! (lambda (as) as)))

;; ppType's names for tycons and type variables, as reps.
(define hs-names
  '(("intPrimTy" . int) ("int8PrimTy" . int8) ("int16PrimTy" . int16)
    ("int32PrimTy" . int32) ("int64PrimTy" . int64) ("wordPrimTy" . word)
    ("word8PrimTy" . word8) ("word16PrimTy" . word16) ("word32PrimTy" . word32)
    ("word64PrimTy" . word64) ("charPrimTy" . word) ("addrPrimTy" . addr)
    ("floatPrimTy" . float) ("doublePrimTy" . double)
    ("byteArrayPrimTy" . unlifted) ("threadIdPrimTy" . unlifted)
    ("compactPrimTy" . unlifted) ("stackSnapshotPrimTy" . unlifted)
    ("bcoPrimTy" . lifted) ("realWorldTy" . lifted)
    ("alphaTy" . lifted) ("betaTy" . lifted) ("gammaTy" . lifted)
    ("deltaTy" . lifted)
    ("mkStatePrimTy" . zero) ("mkStablePtrPrimTy" . addr)
    ("mkMutVarPrimTy" . unlifted) ("mkMutableArrayPrimTy" . unlifted)
    ("mkSmallMutableArrayPrimTy" . unlifted) ("mkMutableByteArrayPrimTy" . unlifted)
    ("mkArrayPrimTy" . unlifted) ("mkSmallArrayPrimTy" . unlifted)
    ("mkWeakPrimTy" . unlifted) ("mkStableNamePrimTy" . unlifted)
    ("mkMVarPrimTy" . unlifted) ("mkTVarPrimTy" . unlifted)
    ("mkPromptTagPrimTy" . unlifted) ("mkVisFunTyMany" . lifted)))

(define hs-poly
  '(("levPolyAlphaTy" levpoly "a") ("levPolyBetaTy" levpoly "b")
    ("openAlphaTy" reppoly "a") ("openBetaTy" reppoly "b")))

;; A parsed GHC type as a prep s-expression (as prep->sexp gives), or
;; (unmapped ...).
(define (hs->sexp node)
  (let ([head (if (and (pair? node) (eq? (car node) 'app)) (cadr node) node)])
    (cond
      [(and (string? head) (string=? head "mkTupleTy"))
       (let ([parts (map hs->sexp (cdr (list-ref node 3)))])
         (cond
           [(null? parts) 'zero]
           [(exists (lambda (x) (and (pair? x) (memq (car x) '(levpoly reppoly utup))))
                    parts)
            (cons 'utup parts)]
           [else (cons 'tuple parts)]))]
      [(and (string? head) (assoc head hs-names)) => cdr]
      [(and (string? head) (assoc head hs-poly)) => cdr]
      [else (list 'unmapped node)])))

;; A --primop-primop-info line as (CON OCC ARITY ARGS RES), or #f for
;; a vector op. ARGS and RES are reps, as hs->sexp gives.
(define (info-entry line)
  (let* ([rest (after line "primOpInfo ")]
         [con (substring rest 0 (index-of rest #\space))])
    (if (char=? (string-ref con 0) #\()
        #f
        (let* ([body (substring rest (+ (string-length con) 3) (string-length rest))]
               [compare? (starts-with? body "mkCompare ")]
               [q (+ (index-of body #\") 1)]
               [q2 (+ q (index-of (substring body q (string-length body)) #\"))]
               [occ (substring body q q2)]
               ;; After the occ's closing ").
               [types (hs-parse
                       (hs-tokens (substring body (+ q2 2) (string-length body))))])
          (if compare?
              (let ([t (hs->sexp (car types))])
                (list con occ 2 (list t t) 'int))
              (let ([args (cdr (cadr types))])
                (list con occ (length args) (map hs->sexp args)
                      (hs->sexp (caddr types)))))))))

(define (oracle-check bin)
  (let* ([infos (filter (lambda (x) x)
                        (map info-entry
                             (filter (lambda (l) (starts-with? l "primOpInfo "))
                                     (oracle-lines bin "--primop-primop-info"))))]
         [by-con (let ([h (make-hashtable string-hash string=?)])
                   (for-each (lambda (op) (hashtable-set! h (p:primop-con op) op))
                             all-primops)
                   h)])
    (define (switch flag fn)
      (let-values ([(alist default) (switch-table (oracle-lines bin flag) fn)])
        (lambda (con) (let ([p (assoc con alist)]) (if p (cdr p) default)))))
    (let ([effect (switch "--primop-effects" "primOpEffect")]
          [ool (switch "--out-of-line" "primOpOutOfLine")]
          [comm (switch "--commutable" "commutableOp")]
          [bool (lambda (b) (if b "True" "False"))])
      (check-equal! "oracle: 735 non-vector primops" 735 (length infos))
      (check-equal! "oracle: every primop in the table" '()
                    (map car (filter (lambda (x)
                                       (not (hashtable-contains? by-con (car x))))
                                     infos)))
      (check-equal! "oracle: every table primop in GHC's" '()
                    (map p:primop-con
                         (filter (lambda (op) (not (assoc (p:primop-con op) infos)))
                                 all-primops)))
      (check-equal! "oracle: occ, arity, reps, effect, out_of_line, commutable" '()
                    (fold-right
                     (lambda (x acc)
                       (let* ([con (car x)]
                              [op (hashtable-ref by-con con #f)]
                              [want (append (cdr x)
                                            (list (effect con) (ool con) (comm con)))])
                         (if (not op)
                             acc
                             (let ([got (list (p:primop-occ op) (p:primop-arity op)
                                              (map prep->sexp (p:primop-args op))
                                              (prep->sexp (p:primop-res op))
                                              (effect-name (p:primop-effect op))
                                              (bool (p:primop-out_of_line op))
                                              (bool (p:primop-commutable op)))])
                               (if (equal? want got)
                                   acc
                                   (cons (list con 'want want 'got got) acc))))))
                     '() infos)))))

(cond
  [(not (file-exists? primops-txt))
   (printf "primop-table: regeneration skipped (no ~a)\n"
           (if (string=? primops-txt "") "VHC_PRIMOPS_TXT" primops-txt))]
  [else
   (let-values ([(status out err)
                 (gen primops-txt (string-append work "/primop-table.sls"))])
     (check-equal! "regenerate: status 0" 0 status)
     (check! "regenerate: same as the committed table"
             (equal? (slurp-bytes "vhc/backend/primop-table.sls")
                     (slurp-bytes (string-append work "/primop-table.sls")))))
   (let ([bin (string-append (dirname primops-txt) "/genprimopcode/genprimopcode")])
     (if (file-exists? bin)
         (oracle-check bin)
         (printf "primop-table: genprimopcode oracle skipped (no ~a)\n" bin)))])
