;;; Core size spike: writes a big synthetic canonical module (about
;;; 20 MB) for run.ss. See README.md.
;;;
;;; scheme --script spikes/core-size/gen-big.ss [OUT [BYTES]]
;;;
;;; Defaults: build/spikes/core-size/big.vcore, 20000000. Run from the
;;; repo root. The text is built from the shapes of
;;; tests/core/sexp/pass/*.vcore. The same seed gives the same file.
(import (chezscheme))

(define out-path
  (if (pair? (command-line-arguments))
      (car (command-line-arguments))
      "build/spikes/core-size/big.vcore"))
(define target-bytes
  (if (and (pair? (command-line-arguments)) (pair? (cdr (command-line-arguments))))
      (string->number (cadr (command-line-arguments)))
      20000000))

;;; Random numbers (a small LCG, so the file is always the same)

(define seed 12345)
(define (rnd n)
  (set! seed (modulo (+ (* seed 1103515245) 12345) 2147483648))
  (modulo (quotient seed 65536) n))
(define (pick v) (vector-ref v (rnd (vector-length v))))

(define (str . xs)
  (apply string-append
         (map (lambda (x) (if (number? x) (number->string x) x)) xs)))
(define (join sep xs)
  (cond
    [(null? xs) ""]
    [else (fold-left (lambda (acc x) (str acc sep x)) (car xs) (cdr xs))]))

;;; Names. An occ is written with the escapes of §6.1.

(define (q s) (str "\"" s "\""))
(define (e unit mod occ) (str "(e " (q unit) " " (q mod) " " (q occ) ")"))

(define tys "GHC.Internal.Types")
(define prim "GHC.Internal.Prim")
(define gi "ghc-internal")
(define (ty-con mod occ . args)
  (str "(tcon " (e gi mod occ) (apply str (map (lambda (a) (str " " a)) args)) ")"))
(define int-ty (ty-con tys "Int"))
(define intu-ty (ty-con prim "Int#"))
(define bool-ty (ty-con tys "Bool"))
(define type-ty (ty-con tys "Type"))
(define (arrow a b) (str "(arrow tt many " a " " b ")"))
(define int2 (arrow int-ty (arrow int-ty int-ty)))

;;; The external modules (a few units) and the pool of extids.

(define ext-mods
  (list-sort
   (lambda (a b) (or (string<? (car a) (car b))
                     (and (string=? (car a) (car b)) (string<? (cadr a) (cadr b)))))
   (append
    (map (lambda (i) (list "ghc-internal" (str "GHC.Internal.M" i))) (iota 25))
    (map (lambda (i) (list "base" (str "Data.M" i))) (iota 15))
    (map (lambda (i) (list "containers-0.7" (str "Data.Map.M" i))) (iota 5))
    (list (list "ghc-internal" "GHC.Internal.Base") (list "ghc-internal" "GHC.Internal.Classes")
          (list "main" "Big.Util")))))

;; Escapes in occs: a quote, a backslash, a tab, a newline, a lambda.
(define odd-occs
  (list "op\"q" "back\\slash" "tab\there" "nl\nx" (string #\x3bb #\f #\u)))
(define (raw-occ s)
  ;; the escaped text of s
  (apply str
         (map (lambda (c)
                (cond
                  [(char=? c #\") "\\\""]
                  [(char=? c #\\) "\\\\"]
                  [(char=? c #\newline) "\\n"]
                  [(char=? c #\tab) "\\t"]
                  [(or (char<? c #\space) (char>? c #\~))
                   (str "\\x" (string-downcase (number->string (char->integer c) 16)) ";")]
                  [else (string c)]))
              (string->list s))))

;; An extid: (unit mod occ type-text idkind). Occs of the pool are
;; unique within a module.
(define n-ext 3000)
(define eq-class (e gi "GHC.Internal.Classes" "Eq"))
(define (eq-of t) (str "(tcon " eq-class " " t ")"))
(define ext-pool
  (let loop ([i 0] [acc '()])
    (cond
      [(= i n-ext) (reverse acc)]
      [else
       (let* ([m (list-ref ext-mods (modulo (* i 7) (length ext-mods)))]
              [occ (if (and (= (modulo i 500) 0) (< (quotient i 500) 5))
                       (list-ref odd-occs (quotient i 500))
                       (str "fn" i))]
              [k (modulo i 5)]
              [ty (case k
                    [(0) int2]
                    [(1) (str "(forall (tybndr (l \"a\" 0) " type-ty ") specified (arrow tt many (tv (l \"a\" 0)) (tv (l \"a\" 0))))")]
                    [(2) (arrow int-ty bool-ty)]
                    [(3) (eq-of (ty-con tys (str "T" (modulo i 40)) int-ty))]
                    [else
                     ;; forall a. Eq a => a -> a -> Bool
                     (str "(forall (tybndr (l \"a\" 0) " type-ty ") specified (arrow ct many "
                          (eq-of "(tv (l \"a\" 0))") " (arrow tt many (tv (l \"a\" 0)) (arrow tt many (tv (l \"a\" 0)) "
                          bool-ty "))))")])])
         (loop (+ i 1)
               (cons (list (car m) (cadr m) occ ty
                           "vanilla"
                           k)
                     acc)))])))

(define ext-bin (list->vector (filter (lambda (x) (= (list-ref x 5) 0)) ext-pool)))
(define ext-una (list->vector (filter (lambda (x) (= (list-ref x 5) 2)) ext-pool)))
(define ext-poly (list->vector (filter (lambda (x) (= (list-ref x 5) 1)) ext-pool)))
(define ext-dict (list->vector (filter (lambda (x) (= (list-ref x 5) 3)) ext-pool)))
(define ext-eqf (list->vector (filter (lambda (x) (= (list-ref x 5) 4)) ext-pool)))
(define (ext-ref x) (e (car x) (cadr x) (raw-occ (caddr x))))

;; Sorted by (unit, module, occ), by code points of the raw strings
;; (the reader says what it takes).
(define (ext<? a b)
  (cond
    [(string<? (car a) (car b)) #t]
    [(string<? (car b) (car a)) #f]
    [(string<? (cadr a) (cadr b)) #t]
    [(string<? (cadr b) (cadr a)) #f]
    [else (string<? (caddr a) (caddr b))]))

;;; Expressions. Each entry has a counter box for the serials: the
;;; k-th l binder printed in the entry has serial k. Everything that
;;; prints a binder takes its serial right when it prints the binder,
;;; and prints in file order.

(define (next! cnt)
  (let ([n (unbox cnt)]) (set-box! cnt (+ n 1)) n))
(define (lname occ n) (str "(l " (q occ) " " n ")"))
(define (int-id cnt occ)
  ;; (values binder-text serial)
  (let ([n (next! cnt)])
    (values (str "(id " (lname occ n) " " int-ty " lifted #f)") n)))

(define var-names '#("x" "y" "n" "go" "acc" "ds" "wild" "z"))

(define (lit-expr cnt)
  (case (rnd 7)
    [(6)
     ;; a string literal is an Addr#: scrutinize it, give an Int
     (let ([n (next! cnt)] [addr (ty-con prim "Addr#")])
       (str "(case " (string-lit) " (id (l \"wild\" " n ") " addr " addr #f) " addr
            " ((alt default () (app (var " (e gi tys "I#")
            ") (lit (num int " (rnd 100) "))))))"))]
    [(0 1 2) (str "(app (var " (e gi tys "I#") ") (lit (num int " (- (rnd 2000) 1000) ")))")]
    [(3) (str "(app (var " (e gi tys "W#") ") (lit (num word " (rnd 100000) ")))")]
    [(4) (str "(app (var " (e gi tys "C#") ") (lit (char " (+ 32 (rnd 900)) ")))")]
    [else (str "(app (var " (e gi tys "D#") ") (lit (num double " (/ (- (rnd 99) 50) (+ 1 (rnd 9))) ")))")]))

(define (string-lit)
  (let loop ([i (rnd 12)] [acc '()])
    (if (= i 0)
        (str "(lit (string #vu8(" (join " " acc) ")))")
        (loop (- i 1) (cons (number->string (rnd 256)) acc)))))

;; env: list of serials of in-scope Int locals with their occ.
(define (leaf env cnt)
  (let ([k (rnd 10)])
    (cond
      [(and (pair? env) (< k 6))
       (let ([b (list-ref env (rnd (length env)))])
         (str "(var " (lname (car b) (cdr b)) ")"))]
      [(< k 8) (lit-expr cnt)]
      [else (str "(var " (ext-ref (pick ext-bin)) ")")])))

;; An expression of type Int (sloppy: neither the reader nor Lint 1 checks
;; types) with depth d.
(define (gen d env cnt)
  (cond
    [(= d 0) (leaf env cnt)]
    [else
     (case (rnd 10)
       [(0 1)
        ;; call of an overloaded function: type arg, dictionary, args
        (let* ([f (pick ext-eqf)]
               [a (gen (- d 1) env cnt)]
               [b (gen (- d 1) env cnt)])
          (str "(app (var " (ext-ref f) ") (tyarg " int-ty ") (var " (ext-ref (pick ext-dict)) ") " a " " b ")"))]
       [(2)
        (let* ([f (pick ext-poly)] [a (gen (- d 1) env cnt)])
          (str "(app (var " (ext-ref f) ") (tyarg " int-ty ") " a ")"))]
       [(9)
        ;; a newtype cast
        (let* ([a (gen (- d 1) env cnt)])
          (str "(cast " a " (co representational " (str "(tcon " (e "main" "Big" "Age") ")") " " int-ty "))"))]
       [(3)
        (let* ([f (pick ext-una)] [a (gen (- d 1) env cnt)])
          (str "(app (var " (ext-ref f) ") " a ")"))]
       [(4)
        ;; let
        (let* ([occ (pick var-names)])
          (let-values ([(bnd n) (int-id cnt occ)])
            (let* ([rhs (gen (- d 1) env cnt)]
                   [body (gen (- d 1) (cons (cons occ n) env) cnt)])
              (str "(let (nonrec " bnd " " rhs ") " body ")"))))]
       [(5)
        ;; local lambda applied to an argument
        (let* ([occ (pick var-names)])
          (let-values ([(bnd n) (int-id cnt occ)])
            (let* ([body (gen (- d 1) (cons (cons occ n) env) cnt)]
                   [arg (gen (- d 1) env cnt)])
              (str "(app (lam (" bnd ") " body ") " arg ")"))))]
       [(6)
        ;; case on an Int# literal, with a default and literal alts
        (let* ([n (next! cnt)]
               [cb (str "(id " (lname "wild" n) " " intu-ty " int #f)")]
               [a1 (gen (- d 1) env cnt)]
               [a2 (gen (- d 1) env cnt)]
               [a3 (gen (- d 1) env cnt)])
          (str "(case (lit (num int " (rnd 100) ")) " cb " " intu-ty
               " ((alt default () " a1 ") (alt (alit (num int " (rnd 50) ")) () " a2
               ") (alt (alit (num int " (+ 50 (rnd 50)) ")) () " a3 ")))"))]
       [else
        ;; case on a boxed int, one constructor alt with a binder
        (let* ([scrut (gen (- d 1) env cnt)])
          (let-values ([(cb cn) (int-id cnt "wild")])
            (let ([n (next! cnt)])
              (let* ([env2 (cons (cons "wild" cn) env)]
                     [rhs (gen (- d 1) env2 cnt)])
                (str "(case " scrut " " cb " " int-ty
                     " ((alt (acon " (e gi tys "I#") ") ((id " (lname "n" n) " " intu-ty " int #f)) "
                     rhs ")))")))))])]))

(define (lam-of cnt d)
  ;; a lambda with 1-3 Int binders and a body of depth d
  (let loop ([i (+ 1 (rnd 3))] [bnds '()] [env '()])
    (cond
      [(= i 0) (str "(lam (" (join " " (reverse bnds)) ") " (gen d env cnt) ")")]
      [else
       (let ([occ (pick var-names)])
         (let-values ([(bnd n) (int-id cnt occ)])
           (loop (- i 1) (cons bnd bnds) (cons (cons occ n) env))))])))

(define (info-of cnt)
  (case (rnd 4)
    [(0) #f]
    [(1) (str "(info (pragma noinline (before 2) #f funlike) nounf)")]
    [(2) (str "(info (pragma inline always #f funlike) (unfolding srcuser #t (unfwhen 1 #f #t) "
              (lam-of cnt 2) "))")]
    [else (str "(info #f (unfolding srcsystem #t (unfifargs (10 0) 30 20) " (lam-of cnt 2) "))")]))

;; One top-level entry for binder number i.
(define (binding i)
  (let* ([cnt (box 0)]
         [forall? (= (modulo i 5) 0)]
         [occ (if (= (modulo i 97) 0)
                  (str (list-ref odd-occs (modulo i 5)) "_" i)
                  (str "f" i))]
         [self (e "main" "Big" (raw-occ occ))])
    (cond
      [forall?
       ;; forall a. a -> a, with a type binder: its serial is first
       (let* ([a (next! cnt)]
              [ty (str "(forall (tybndr " (lname "a" a) " " type-ty ") specified (arrow tt many (tv "
                       (lname "a" a) ") (tv " (lname "a" a) ")))")]
              [info (info-of cnt)]
              [b (next! cnt)]
              [x (next! cnt)]
              [body (str "(lam ((tybndr " (lname "a" b) " " type-ty ") (id " (lname "x" x) " (tv "
                         (lname "a" b) ") lifted #f)) (var " (lname "x" x) "))")])
         (str "(nonrec (id " self " " ty " lifted " (or info "#f") ") " body ")"))]
      [else
       (let* ([info (info-of cnt)]
              [body (lam-of cnt (+ 3 (rnd 4)))])
         (if (= (modulo i 11) 0)
             ;; a rec group of one def
             (str "(rec (def (id " self " " int2 " lifted " (or info "#f") ") " body "))")
             (str "(nonrec (id " self " " int2 " lifted " (or info "#f") ") " body ")")))])))

;; A binding of one long line: a chain of about 500 KB of nested lets.
(define (long-binding i)
  (let* ([cnt (box 0)]
         [p (next! cnt)]
         [self (e "main" "Big" (str "long" i))])
    (let loop ([k 0] [env '()] [pre '()] [post '()])
      (cond
        [(< k 3000)
         (let ([occ (pick var-names)])
           (let-values ([(bnd n) (int-id cnt occ)])
             (let ([rhs (gen 1 env cnt)])
               (loop (+ k 1)
                     (let ([env2 (cons (cons occ n) env)])
                       (if (> (length env2) 6) (list-head env2 6) env2))
                     (cons (str "(let (nonrec " bnd " " rhs ") ") pre)
                     (cons ")" post)))))]
        [else
         (str "(nonrec (id " self " " int2 " lifted #f) (lam ((id (l \"p\" "
              p ") " int-ty " lifted #f)) "
              (apply str (reverse pre)) (leaf env cnt) (apply str post) "))")]))))

;;; The file

(define (extid-line x)
  (str "(extid " (ext-ref x) " " (cadddr x) " lifted " (list-ref x 4) ")"))

(define fixed-extids
  ;; from the fixtures; the big ones above are all fnN or odd
  (list
   (list gi "GHC.Internal.Types" "I#" (arrow intu-ty int-ty) "worker" 9)
   (list gi "GHC.Internal.Types" "W#" (arrow (ty-con prim "Word#") (ty-con tys "Word")) "worker" 9)
   (list gi "GHC.Internal.Types" "C#" (arrow (ty-con prim "Char#") (ty-con tys "Char")) "worker" 9)
   (list gi "GHC.Internal.Types" "D#" (arrow (ty-con prim "Double#") (ty-con tys "Double")) "worker" 9)))

(define (boxed-decl occ con prim-occ)
  (list gi "GHC.Internal.Types" occ
        (str "(extdecl (data " (e gi tys occ) " () " type-ty " ((con " (e gi tys con)
             " 1 () () ((field many " (ty-con prim prim-occ) " int (srcbang unpnone strnone) lazy #f)) "
             (ty-con tys occ) " " (e gi tys con) " ((reparg " (ty-con prim prim-occ)
             " int #f)) #f))))")))

(define extdecls
  (list
   (boxed-decl "Char" "C#" "Char#")
   (boxed-decl "Double" "D#" "Double#")
   (boxed-decl "Word" "W#" "Word#")
   (list gi "GHC.Internal.Prim" "Int#"
         (str "(extdecl (prim " (e gi prim "Int#") " () " type-ty "))"))
   (list gi "GHC.Internal.Types" "Bool"
         (str "(extdecl (data " (e gi tys "Bool") " () " type-ty " ((con " (e gi tys "False")
              " 1 () () () " bool-ty " " (e gi tys "False") " () #f) (con " (e gi tys "True")
              " 2 () () () " bool-ty " " (e gi tys "True") " () #f))))"))
   (list gi "GHC.Internal.Types" "Int"
         (str "(extdecl (data " (e gi tys "Int") " () " type-ty " ((con " (e gi tys "I#")
              " 1 () () ((field many " intu-ty " int (srcbang unpnone strnone) lazy #f)) " int-ty " "
              (e gi tys "I#") " ((reparg " intu-ty " int #f)) #f))))"))))

;; Abstract tycons for the ones the extids use, so Lint finds them.
;; The kind is always Type (Lint does not check kinds).
(define (abstract-decl mod occ n-args)
  (list gi mod occ
        (str "(extdecl (abstract " (e gi mod occ) " ("
             (join " " (map (lambda (i) (str "(tcb (tybndr (l \"a\" " i ") " type-ty ") anon)"))
                            (iota n-args)))
             ") " type-ty "))")))
(define abstract-decls
  (append
   (list (abstract-decl "GHC.Internal.Types" "Type" 0)
         (abstract-decl "GHC.Internal.Prim" "Addr#" 0)
         (abstract-decl "GHC.Internal.Prim" "Char#" 0)
         (abstract-decl "GHC.Internal.Prim" "Double#" 0)
         (abstract-decl "GHC.Internal.Prim" "Word#" 0)
         (abstract-decl "GHC.Internal.Classes" "Eq" 1))
   (map (lambda (i) (abstract-decl tys (str "T" i) 1)) (iota 40))))

;; The own newtype Age, used by the casts.
(define age-axiom
  (str "(axiom " (e "main" "Big" "N:Age") " representational " (e "main" "Big" "Age")
       " ((branch () () () () " int-ty " ())))"))
(define age-decl
  (str "(newtype " (e "main" "Big" "Age") " () " type-ty " (con " (e "main" "Big" "Age")
       " 1 () () ((field many " int-ty " lifted (srcbang unpnone strnone) lazy #f)) "
       "(tcon " (e "main" "Big" "Age") ") " (e "main" "Big" "Age")
       " ((reparg " int-ty " lifted #f)) #f) " (e "main" "Big" "N:Age") ")"))

(define (header-line)
  (str "(header \"main\" \"Big\" (flags 1 () ()) ("
       (join " " (map (lambda (m) (str "(dep " (q (car m)) " " (q (cadr m)) ")"))
                      (filter (lambda (m) (not (equal? (car m) "main"))) ext-mods)))
       ") ((export nsvar " (e "main" "Big" "f1") ") (export nsvar " (e "main" "Big" "f2") ")) #t)"))

(system "mkdir -p build/spikes/core-size")
(call-with-output-file out-path
  (lambda (p)
    (define bytes 0)
    (define (line! s)
      (put-string p s)
      (newline p)
      (set! bytes (+ bytes (string-length s) 1)))
    (line! "(vhc-core 1)")
    (line! (header-line))
    (line! age-decl)
    (line! age-axiom)
    (for-each (lambda (x) (line! (extid-line x)))
              (list-sort ext<? (append fixed-extids ext-pool)))
    (for-each (lambda (x) (line! (cadddr x)))
              (list-sort ext<? (append abstract-decls extdecls)))
    (let loop ([i 1])
      (when (< bytes target-bytes)
        (line! (if (= (modulo i 1000) 500) (long-binding i) (binding i)))
        (loop (+ i 1))))
    (display (str out-path ": " bytes " bytes\n")))
  'replace)
