;;; The backend interface (vhc/chr/iface.chr, spec §9.2, D194): the
;;; schema, the hashes, and (vhc backend iface)'s write and read, in
;;; this process and in another one.
(import (chezscheme) (tests harness) (tests unit-util)
        (only (checker schema) read-schema schema->sigs)
        (vhc std)
        (vhc backend iface)
        (prefix (ychr ground-types iface) iface:)
        (prefix (ychr ground-types core) core:))

(define work "build/test-iface")

(system (string-append "rm -rf " work " && mkdir -p " work))

;;; The schema

(define schema
  (call-with-input-file "build/gen/ychr/ground-types/iface.schema.scm" read))

(define types
  (filter (lambda (x) (and (pair? x) (eq? (car x) 'type))) (cddr schema)))

(define (type-constructors t)
  (filter (lambda (x) (and (pair? x) (eq? (car x) 'constructor))) (cdddr t)))

(define constructors
  (fold-right (lambda (t acc) (append (type-constructors t) acc)) '() types))

;; (field LABEL TYPE) of each field of entry k.
(define (entry-fields k)
  (map (lambda (f) (list (car f) (cadr f) (caddr f))) (cddddr k)))

(define (constructor-named c)
  (find (lambda (k) (eq? (cadr k) c)) constructors))

(check-equal! "iface header"
              '(ychr-schema 2 (module iface) (library (ychr ground-types iface)))
              (list (car schema) (cadr schema) (caddr schema) (cadddr schema)))

(check-equal! "iface types and constructors"
              '((format vhc-iface)
                (iface iface)
                (binder binder)
                (kind fun caf static_con static_pap unlifted)
                (tycon tycon)
                (dkind data newtype class prim)
                (dcon dcon)
                (cfield cfield)
                (repr tag record box pair nil erased)
                (ref ref)
                (static static))
              (map (lambda (t) (cons (cadr t) (map cadr (type-constructors t)))) types))

(check-equal! "constructors and their fields"
              '((vhc-iface (version int))
                (iface (unit string) (module string) (level int) (core_hash int)
                       (runtime int) (binders (list iface:binder))
                       (tycons (list iface:tycon))
                       (refs (list iface:ref))
                       (statics (list iface:static)) (capi bool))
                (binder (occ string) (kind iface:kind) (rep core:rep) (exported bool))
                (fun (arity int))
                (caf)
                (static_con (con core:name))
                (static_pap (arity int))
                (unlifted)
                (tycon (occ string) (dkind iface:dkind) (cons (list iface:dcon)))
                (data) (newtype) (class) (prim)
                (dcon (occ string) (tag int) (fields (list iface:cfield))
                      (repr iface:repr))
                (cfield (rep core:rep) (strict bool))
                (tag)
                (record (uid string))
                (box) (pair) (nil) (erased)
                (ref (dep core:dep) (static bool))
                (static (k1 int) (k2 int) (top string)))
              (map (lambda (k) (cons (cadr k) (map cdr (entry-fields k)))) constructors))

(let ([fields (apply append (map entry-fields constructors))])
  (check-equal! "fields are labelled" '() (filter (lambda (f) (not (cadr f))) fields)))

;; The quoted names keep their spelling.
(check-equal! "fun entry" '(constructor fun iface__fun (scheme make-fun fun?))
              (list-head (constructor-named 'fun) 4))
(check-equal! "class entry" '(constructor class iface__class (scheme class class?))
              (list-head (constructor-named 'class) 4))

(check-equal! "checker reads the schema" '()
              (let-values ([(facts msgs) (schema->sigs (read-schema "build/gen" 'iface))])
                msgs))

;;; Hashes. Standard FNV-1a 64 vectors, and one checked with another
;;; implementation.

(check-equal! "fnv1a-64 empty" #xcbf29ce484222325 (fnv1a-64 #vu8()))
(check-equal! "fnv1a-64 a" #xaf63dc4c8601ec8c (fnv1a-64 (string->utf8 "a")))
(check-equal! "fnv1a-64 hello" #xa430d84680aabd0b (fnv1a-64 (string->utf8 "hello")))
(check-equal! "fnv1a-64 lifted!,int" #x62e44421a096a759
              (fnv1a-64 (string->utf8 "lifted!,int")))
(check! "fnv1a-64 1 MB" (< (fnv1a-64 (make-bytevector 1000000 255)) (expt 2 64)))

(check-equal! "hash-hex pads" "00000000000000ff" (hash-hex 255))

;; The runtime hash: names sorted, one per line.
(check-equal! "runtime-fingerprint text"
              (fnv1a-64 (string->utf8 "a\nb\nprim:+^\n"))
              (runtime-fingerprint '(prim:+^ b a)))
(check-equal! "runtime-fingerprint ignores the order"
              (runtime-fingerprint '(x y z)) (runtime-fingerprint '(z x y)))
(check! "runtime-fingerprint sees a new name"
        (not (= (runtime-fingerprint '(x y)) (runtime-fingerprint '(x y z)))))
(check-equal! "runtime-fingerprint of none" (fnv1a-64 #vu8()) (runtime-fingerprint '()))
(check-equal! "hash-hex lower case" "cbf29ce484222325" (hash-hex #xcbf29ce484222325))

;; FNV-1a 128: the standard vectors, and one from another
;; implementation.
(check-equal! "fnv1a-128 empty" #x6c62272e07bb014262b821756295c58d (fnv1a-128 #vu8()))
(check-equal! "fnv1a-128 a" #xd228cb696f1a8caf78912b704e4a8964
              (fnv1a-128 (string->utf8 "a")))
(check-equal! "fnv1a-128 a, by the formula"
              (mod (* (bitwise-xor #x6c62272e07bb014262b821756295c58d #x61)
                      (+ (expt 2 88) #x13b))
                   (expt 2 128))
              (fnv1a-128 (string->utf8 "a")))
(check-equal! "fnv1a-128 foobar" #x343e1662793c64bf6f0d3597ba446f18
              (fnv1a-128 (string->utf8 "foobar")))
(check-equal! "fnv1a-128 main:M:0" #x5ac46b47fe659b10982e55c42ff5cabb
              (fnv1a-128 (string->utf8 "main:M:0")))

;;; con-uid

(define (tcon occ)
  (core:make-tcon (core:make-e "ghc-internal" "GHC.Internal.Types" occ) '()))
(define int-ty (tcon "Int"))
(define bool-ty (tcon "Bool"))
(define int-prim-ty (tcon "Int#"))

;; A Core con of M with these repargs. Only name and repargs matter here.
(define (con occ args)
  (let ([n (core:make-e "main" "M" occ)])
    (core:make-con n 1 '() '() '() (core:make-tv n) n args #f)))

(define (con-uid-text occ args)
  (con-uid (con occ args)))

(define lazy-int (core:make-reparg int-ty core:lifted #f))
(define strict-int (core:make-reparg int-ty core:lifted #t))
(define lazy-bool (core:make-reparg bool-ty core:lifted #f))
(define raw-int (core:make-reparg int-prim-ty core:int #f))

(check-equal! "con-uid text"
              (string-append "main:M.Just%rtd%"
                             (hash-hex
                              (fnv1a-64
                               (string->utf8
                                (string-append
                                 "(e \"main\" \"M\" \"Just\")"
                                 " (reparg (tcon (e \"ghc-internal\""
                                 " \"GHC.Internal.Types\" \"Int\")) lifted #f)")))))
              (con-uid-text "Just" (list lazy-int)))
(check! "con-uid strict differs"
        (not (string=? (con-uid-text "Just" (list lazy-int))
                       (con-uid-text "Just" (list strict-int)))))
(check! "con-uid type differs, same rep"
        (not (string=? (con-uid-text "Just" (list lazy-int))
                       (con-uid-text "Just" (list lazy-bool)))))
(check! "con-uid name differs"
        (not (string=? (con-uid-text "Just" (list lazy-int))
                       (con-uid-text "Some" (list lazy-int)))))
(check-equal! "con-uid ignores the tag"
              (con-uid-text "Just" (list lazy-int))
              (let ([n (core:make-e "main" "M" "Just")])
                (con-uid (core:make-con n 2 '() '() '() (core:make-tv n) n
                                        (list lazy-int) #f))))
(check-equal! "con-uid is pure"
              (con-uid-text "Just" (list lazy-int))
              (con-uid-text "Just" (list (core:make-reparg int-ty core:lifted #f))))
;; The uid starts with the rtd symbol, so an occ with `.` is escaped.
(check-equal! "con-uid escapes the occ"
              (string-append "main:M.:%.%rtd%"
                             (hash-hex
                              (fnv1a-64
                               (string->utf8
                                (string-append
                                 "(e \"main\" \"M\" \":.\")"
                                 " (reparg (tcon (e \"ghc-internal\""
                                 " \"GHC.Internal.Types\" \"Int\")) lifted #f)")))))
              (con-uid-text ":." (list lazy-int)))
(check-error! "con-uid nullary" (lambda () (con-uid-text "Nothing" '())))
(check-equal! "con-uid local name" "local constructor name"
              (guard (c [(message-condition? c) (condition-message c)])
                (let ([n (core:make-l "K" 0)])
                  (con-uid (core:make-con n 1 '() '() '() (core:make-tv n) n
                                          (list lazy-int) #f)))))

;;; Round trip through a file

(define lazy-field (iface:make-cfield core:lifted #f))
(define strict-field (iface:make-cfield core:lifted #t))
(define int-field (iface:make-cfield core:int #f))
;; An unpacked sum field and an unboxed tuple field: one cfield each.
(define sum-field (iface:make-cfield (core:make-sum (list core:int core:lifted)) #t))
(define tuple-field (iface:make-cfield (core:make-tuple (list core:int core:double)) #f))
(define b-fields (list strict-field int-field))
(define b-uid (con-uid-text "B" (list strict-int raw-int)))
(define u-uid (con-uid-text "U" (list lazy-int lazy-int)))

;; Two static entries. The keys are near 2^64, so they are bignums.
(define big1 (- (expt 2 64) 1))
(define big2 (- (expt 2 64) 2))
(define statics
  (list (iface:make-static big1 #x123 "$static:0")
        (iface:make-static #x8000000000000000 big2 "$static:1")))

(define m
  (iface:make-iface
   "main" "M" 1 (fnv1a-64 (string->utf8 "(vhc-core 1)\n")) (runtime-fingerprint '(a b))
   (list (iface:make-binder "f" (iface:make-fun 2) core:lifted #t)
         (iface:make-binder "g" (iface:make-static_pap 1) core:lifted #f)
         (iface:make-binder "n" iface:caf core:lifted #f)
         (iface:make-binder "nothing"
                            (iface:make-static_con
                             (core:make-e "ghc-internal" "GHC.Internal.Maybe" "Nothing"))
                            core:lifted #f)
         (iface:make-binder "s" iface:unlifted core:addr #f))
   (list (iface:make-tycon
          "C" iface:class
          (list (iface:make-dcon "C:C" 1 (list lazy-field) iface:erased)))
         (iface:make-tycon
          "L" iface:data
          (list (iface:make-dcon "Nil" 1 '() iface:nil)
                (iface:make-dcon "Cons" 2 (list lazy-field lazy-field) iface:pair)))
         (iface:make-tycon
          "N" iface:newtype
          (list (iface:make-dcon "MkN" 1 (list lazy-field) iface:erased)))
         (iface:make-tycon
          "T" iface:data
          (list (iface:make-dcon "A" 1 '() iface:tag)
                (iface:make-dcon "B" 2 b-fields (iface:make-record b-uid))))
         (iface:make-tycon "Tuple2#" iface:prim '())
         (iface:make-tycon
          "U" iface:data
          (list (iface:make-dcon "U" 1 (list sum-field tuple-field)
                                 (iface:make-record u-uid)))))
   (list (iface:make-ref (core:make-dep "ghc-internal" "GHC.Internal.Maybe") #t)
         (iface:make-ref (core:make-dep "ghc-internal" "GHC.Internal.Show") #f))
   statics #t))

(define path (string-append work "/M.vbi"))

(write-iface! path m)

(check! "no tmp file left" (not (file-exists? (string-append path ".tmp"))))

(let* ([m2 (read-iface path "main" "M")]
       [bs (iface:iface-binders m2)]
       [ts (iface:iface-tycons m2)]
       [b-con (cadr (iface:tycon-cons (list-ref ts 3)))]
       [u-con (car (iface:tycon-cons (list-ref ts 5)))])
  (check! "read iface?" (iface:iface? m2))
  (check-equal! "read unit" "main" (iface:iface-unit m2))
  (check-equal! "read module" "M" (iface:iface-module m2))
  (check-equal! "read level" 1 (iface:iface-level m2))
  (check-equal! "read core_hash" (iface:iface-core_hash m) (iface:iface-core_hash m2))
  (check-equal! "read runtime" (runtime-fingerprint '(a b)) (iface:iface-runtime m2))
  (check-equal! "read binder occs" '("f" "g" "n" "nothing" "s")
                (map iface:binder-occ bs))
  (check-equal! "read fun arity" 2 (iface:fun-arity (iface:binder-kind (car bs))))
  (check-equal! "read exported" '(#t #f #f #f #f) (map iface:binder-exported bs))
  (check-equal! "read static_pap" 1
                (iface:static_pap-arity (iface:binder-kind (cadr bs))))
  (check! "read caf" (iface:caf? (iface:binder-kind (caddr bs))))
  (check-equal! "read static_con" "Nothing"
                (core:e-occ (iface:static_con-con (iface:binder-kind (cadddr bs)))))
  (check! "read unlifted" (iface:unlifted? (iface:binder-kind (list-ref bs 4))))
  (check! "read addr rep" (core:addr? (iface:binder-rep (list-ref bs 4))))
  (check-equal! "read tycon occs" '("C" "L" "N" "T" "Tuple2#" "U")
                (map iface:tycon-occ ts))
  (check! "read dkinds"
          (and (iface:class? (iface:tycon-dkind (car ts)))
               (iface:data? (iface:tycon-dkind (cadr ts)))
               (iface:newtype? (iface:tycon-dkind (caddr ts)))
               (iface:prim? (iface:tycon-dkind (list-ref ts 4)))))
  (check-equal! "read prim has no cons" '() (iface:tycon-cons (list-ref ts 4)))
  (check! "read nil and pair"
          (let ([cs (iface:tycon-cons (cadr ts))])
            (and (iface:nil? (iface:dcon-repr (car cs)))
                 (iface:pair? (iface:dcon-repr (cadr cs))))))
  (check! "read erased"
          (iface:erased? (iface:dcon-repr (car (iface:tycon-cons (car ts))))))
  (check! "read tag"
          (iface:tag? (iface:dcon-repr (car (iface:tycon-cons (list-ref ts 3))))))
  (check-equal! "read dcon tag" 2 (iface:dcon-tag b-con))
  (check-equal! "read record uid" b-uid (iface:record-uid (iface:dcon-repr b-con)))
  (check-equal! "read fields" '(#t #f)
                (map iface:cfield-strict (iface:dcon-fields b-con)))
  (check! "read field reps"
          (let ([rs (map iface:cfield-rep (iface:dcon-fields b-con))])
            (and (core:lifted? (car rs)) (core:int? (cadr rs)))))
  (check-equal! "read sum and tuple fields: one cfield each" 2
                (length (iface:dcon-fields u-con)))
  (check! "read sum field"
          (let ([f (car (iface:dcon-fields u-con))])
            (and (iface:cfield-strict f)
                 (core:sum? (iface:cfield-rep f))
                 (core:int? (car (core:sum-reps (iface:cfield-rep f)))))))
  (check! "read tuple field"
          (let ([r (iface:cfield-rep (cadr (iface:dcon-fields u-con)))])
            (and (core:tuple? r) (core:double? (cadr (core:tuple-reps r))))))
  (check-equal! "read refs"
                '(("ghc-internal" "GHC.Internal.Maybe" #t)
                  ("ghc-internal" "GHC.Internal.Show" #f))
                (map (lambda (r)
                       (let ([d (iface:ref-dep r)])
                         (list (core:dep-unit d) (core:dep-module d)
                               (iface:ref-static r))))
                     (iface:iface-refs m2)))
  (check-equal! "read statics"
                (list (list big1 #x123 "$static:0")
                      (list #x8000000000000000 big2 "$static:1"))
                (map (lambda (st)
                       (list (iface:static-k1 st) (iface:static-k2 st)
                             (iface:static-top st)))
                     (iface:iface-statics m2)))
  (check-equal! "read capi" #t (iface:iface-capi m2)))

;; Writing again replaces the file.
(write-iface! path (iface:iface-with-level m 2))
(check-equal! "write again replaces" 2 (iface:iface-level (read-iface path "main" "M")))
(write-iface! path m)

;; A failed write keeps the old file and leaves no tmp file. fasl-write
;; can't write a procedure.
(check-error! "failed write raises"
              (lambda () (write-iface! path (iface:iface-with-binders m (list car)))))
(check! "failed write: no tmp file" (not (file-exists? (string-append path ".tmp"))))
(check-equal! "failed write: old file kept" 1
              (iface:iface-level (read-iface path "main" "M")))

;;; read-iface-file: any module, whatever the file is called

(let ([other (string-append work "/Other.vbi")])
  (write-iface! other m)
  (check-equal! "read-iface-file ignores the name" "M"
                (iface:iface-module (read-iface-file other))))

;;; print-iface

(define m-text
  (call-with-string-output-port (lambda (out) (print-iface out m))))

(check-equal! "print-iface"
              (string-append
               "(vhc-iface 3)\n"
               "(iface \"main\" \"M\" 1 #x" (hash-hex (iface:iface-core_hash m))
               " #x" (hash-hex (runtime-fingerprint '(a b))) " #t)\n"
               "(binder \"f\" (fun 2) lifted #t)\n"
               "(binder \"g\" (static_pap 1) lifted #f)\n"
               "(binder \"n\" caf lifted #f)\n"
               "(binder \"nothing\" (static_con (e \"ghc-internal\" \"GHC.Internal.Maybe\""
               " \"Nothing\")) lifted #f)\n"
               "(binder \"s\" unlifted addr #f)\n"
               "(tycon \"C\" class ((dcon \"C:C\" 1 ((cfield lifted #f)) erased)))\n"
               "(tycon \"L\" data ((dcon \"Nil\" 1 () nil)"
               " (dcon \"Cons\" 2 ((cfield lifted #f) (cfield lifted #f)) pair)))\n"
               "(tycon \"N\" newtype ((dcon \"MkN\" 1 ((cfield lifted #f)) erased)))\n"
               "(tycon \"T\" data ((dcon \"A\" 1 () tag)"
               " (dcon \"B\" 2 ((cfield lifted #t) (cfield int #f))"
               " (record \"" b-uid "\"))))\n"
               "(tycon \"Tuple2#\" prim ())\n"
               "(tycon \"U\" data ((dcon \"U\" 1 ((cfield (sum int lifted) #t)"
               " (cfield (tuple int double) #f)) (record \"" u-uid "\"))))\n"
               "(ref (dep \"ghc-internal\" \"GHC.Internal.Maybe\") #t)\n"
               "(ref (dep \"ghc-internal\" \"GHC.Internal.Show\") #f)\n"
               "(static #xffffffffffffffff #x0000000000000123 \"$static:0\")\n"
               "(static #x8000000000000000 #xfffffffffffffffe \"$static:1\")\n")
              m-text)

;; Each line is one datum Chez can read; the hash reads as the number.
(let ([lines (map (lambda (l) (read (open-string-input-port l))) (split-lines m-text))])
  (check-equal! "print-iface lines read" 17 (length lines))
  (check-equal! "print-iface hash reads back" (iface:iface-core_hash m)
                (list-ref (cadr lines) 4))
  (check-equal! "print-iface runtime reads back" (iface:iface-runtime m)
                (list-ref (cadr lines) 5))
  (check-equal! "print-iface capi reads back" #t (list-ref (cadr lines) 6))
  (check-equal! "print-iface static reads back" (list 'static big1 #x123 "$static:0")
                (list-ref lines 15)))

;; A box and a string that needs escapes.
(check-equal! "print-iface box and escapes"
              (string-append
               "(vhc-iface 3)\n"
               "(iface \"a\\\"b\" \"M\" 0 #x00000000000000ff #x0000000000000010 #f)\n"
               "(tycon \"I\" data ((dcon \"I#\" 1 ((cfield int #f)) box)))\n")
              (call-with-string-output-port
               (lambda (out)
                 (print-iface out
                              (iface:make-iface
                               "a\"b" "M" 0 255 16 '()
                               (list (iface:make-tycon
                                      "I" iface:data
                                      (list (iface:make-dcon "I#" 1 (list int-field)
                                                             iface:box))))
                               '() '() #f)))))

;;; Bad files

(define (write-fasls! file xs)
  (call-with-binary-output-file file
    (lambda (p) (for-each (lambda (x) (fasl-write x p)) xs))))

;; The message of the condition read-iface raises on file.
(define (read-message file unit module)
  (guard (c [(message-condition? c) (condition-message c)])
    (read-iface file unit module)))

(check-error! "wrong module" (lambda () (read-iface path "main" "Other")))
(check-equal! "wrong module message"
              (format "~a: backend interface of main:M, expected main:Other" path)
              (read-message path "main" "Other"))
(check-equal! "wrong unit message"
              (format "~a: backend interface of main:M, expected base:M" path)
              (read-message path "base" "M"))

(define old (string-append work "/old.vbi"))
(write-fasls! old (list (iface:make-vhc-iface 99) m))
(check-error! "version mismatch" (lambda () (read-iface old "main" "M")))
(check-equal! "version mismatch message"
              (format (string-append "~a: backend interface version 99, this vhc-backend"
                                     " reads ~a: compile the module again")
                      old iface-version)
              (read-message old "main" "M"))

(check-equal! "iface-version is 3" 3 iface-version)

;; A version 1 file (no runtime field) is rejected.
(define v1 (string-append work "/v1.vbi"))
(write-fasls! v1 (list (iface:make-vhc-iface 1) m))
(check-equal! "version 1 rejected"
              (format (string-append "~a: backend interface version 1, this vhc-backend"
                                     " reads 3: compile the module again")
                      v1)
              (read-message v1 "main" "M"))

;; A version 2 file (no statics, no capi flag) is rejected.
(define v2 (string-append work "/v2.vbi"))
(write-fasls! v2 (list (iface:make-vhc-iface 2) m))
(check-error! "version 2 raises" (lambda () (read-iface v2 "main" "M")))
(check-equal! "version 2 rejected"
              (format (string-append "~a: backend interface version 2, this vhc-backend"
                                     " reads 3: compile the module again")
                      v2)
              (read-message v2 "main" "M"))

(define extra (string-append work "/extra.vbi"))
(write-fasls! extra (list (iface:make-vhc-iface iface-version) m 42))
(check-equal! "data after the body"
              (format "~a: data after the backend interface" extra)
              (read-message extra "main" "M"))

(define list-file (string-append work "/list.vbi"))
(write-fasls! list-file (list '(1 2 3)))
(check-equal! "not an interface" (format "~a: not a backend interface" list-file)
              (read-message list-file "main" "M"))

(define no-body (string-append work "/nobody.vbi"))
(write-fasls! no-body (list (iface:make-vhc-iface iface-version)))
(check-equal! "no body" (format "~a: backend interface with no body" no-body)
              (read-message no-body "main" "M"))

(define empty (string-append work "/empty.vbi"))
(write-fasls! empty '())
(check-error! "empty file" (lambda () (read-iface empty "main" "M")))
(check-equal! "empty file reads as #vu8()" #vu8() (read-file->bytevector empty))

;; Bad fasl data after a good header: still a bad file, not a Chez
;; error.
(let* ([bytes (read-file->bytevector path)]
       [cut (string-append work "/cut.vbi")]
       [junk (string-append work "/junk.vbi")]
       [head-only (string-append work "/head.vbi")])
  (define (write-bytes! file bv)
    (call-with-binary-output-file file (lambda (p) (put-bytevector p bv))))
  (define (prefix n)
    (u8-list->bytevector (list-head (bytevector->u8-list bytes) n)))
  (write-bytes! cut (prefix (quotient (bytevector-length bytes) 2)))
  (write-bytes! junk (u8-list->bytevector
                      (append (bytevector->u8-list (prefix 8))
                              (bytevector->u8-list (string->utf8 "junk junk junk")))))
  (write-bytes! head-only (prefix 8))
  (for-each
   (lambda (file)
     (let ([msg (read-message file "main" "M")])
       (check! (string-append file ": not a backend interface")
               (starts-with? msg (string-append file ": not a backend interface")))))
   (list cut junk head-only)))

(check-equal! "text file" "Makefile: not a backend interface"
              (read-message "Makefile" "main" "M"))
(check-error! "missing file"
              (lambda () (read-iface (string-append work "/none.vbi") "main" "M")))

;;; Another process reads the file (§12 req. 6): the record types are
;;; nongenerative, so a new process sees the same terms.

(define reader (string-append work "/reader.ss"))
(call-with-output-file reader
  (lambda (out)
    (write '(import (chezscheme) (vhc backend iface)
                    (prefix (ychr ground-types iface) iface:))
           out)
    (write `(let* ([x (read-iface ,path "main" "M")]
                   [bs (iface:iface-binders x)])
              (printf "~a ~a ~a\n" (iface:iface-module x) (length bs)
                      (iface:caf? (iface:binder-kind (caddr bs)))))
           out)))

(let-values ([(status out err)
              (run-capture (string-append "timeout 120 " (scheme-command)
                                          " --program " reader))])
  (check-equal! "other process: status" 0 status)
  (check-equal! "other process: output" "M 5 #t\n" out))
