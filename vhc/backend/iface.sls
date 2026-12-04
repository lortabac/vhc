;;; The backend interface file, .vbi (spec §9.2, D194): write and read
;;; it, and the hashes that go in it. The schema is vhc/chr/iface.chr.
;;; Also the inputs that compile and run share: a .vcore read with its
;;; hash, and the runtime's exports.
(library (vhc backend iface)
  (export
    ;; Files
    iface-version write-iface! read-iface read-iface-file bad-iface-error?
    ;; Text, for people and tests
    print-iface
    ;; Uids and hashes
    con-uid fnv1a-64 fnv1a-128 hash-hex runtime-fingerprint
    ;; Inputs of compile and run
    read-core input-hash input-value input-diags load-runtime-exports!)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc core read) read-core-text)
          (only (vhc core print) print-name print-rep print-dep print-reparg)
          (only (vhc core text) put-string-atom! put-int! put-bool!)
          (only (vhc backend names) rtd-symbol)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types iface) iface:))

  #| Note [Untyped fasl]

  fasl-read gives an untyped value (any). The type predicate of the
  schema checks the head constructor, then unsafe-cast gives the value
  its type. read-iface-file does it twice, once per fasl object: the one
  place in the backend that casts. A body of another layout would pass
  the predicate, which is why the format record comes first (Note [Two
  fasl objects] in iface.chr).
  |#

  #| Note [FNV-1a in fixnums]

  64-bit FNV-1a: for each byte, xor it in, then multiply by the prime
  2^40 + 435, mod 2^64. A 64-bit state is a bignum in Chez (fixnums
  have 61 bits), so the plain version allocates on every byte. Here
  the state is two 32-bit halves, hi and lo. lo * 435 and hi * 435 fit
  a fixnum. The 2^40 part only moves the low 24 bits of x (lo xor the
  byte) into hi.
  Measured: 0.5 s per 100 MB, nothing allocated.
  |#

  ;;; Files

  ;; The version in the format record. Bump it on any change to
  ;; iface.chr, or to Core's name, rep or dep.
  ;; 2: the runtime field (D216).
  ;; 3: static entries and the capi flag (D228).
  (define iface-version 3)

  ;; Writes x to path: the format record, then x. Goes through
  ;; path.tmp and a rename, so no half file is ever seen at path. On an
  ;; error the tmp file is deleted and the condition raised again. The
  ;; directory must exist.
  (define (write-iface! path x)
    (let ([tmp (string-append path ".tmp")])
      (guard (c [else (delete-file tmp) (raise c)])
        (call-with-binary-output-file tmp
          (lambda (p)
            (fasl-write (iface:make-vhc-iface iface-version) p)
            (fasl-write x p)))
        (rename-file tmp path))))

  ;; The iface of unit and module in the file at path. Raises as
  ;; read-iface-file does, and when it is the interface of another
  ;; module.
  (define (read-iface path unit module)
    (let ([x (read-iface-file path)])
      (check-module path x unit module)
      x))

  ;; The iface in the file at path, of any module. Raises when the file
  ;; is not a backend interface, has another version or has data after
  ;; the body. See Note [Untyped fasl] and Note [Bad interface errors].
  (define (read-iface-file path)
    (unless (fasl-file? path)
      (error 'read-iface-file (format "~a: not a backend interface" path)))
    (call-with-binary-input-file path
      (lambda (p)
        (let ([v (read-fasl path p)])
          (unless (iface:format-type? v)
            (error 'read-iface-file (format "~a: not a backend interface" path)))
          (check-version path (iface:vhc-iface-version (unsafe-cast v)))
          (let ([w (read-fasl path p)])
            (unless (iface:iface-type? w)
              (error 'read-iface-file (format "~a: backend interface with no body" path)))
            (when (get-u8-opt p)
              (error 'read-iface-file
                     (format "~a: data after the backend interface" path)))
            (unsafe-cast w))))))

  ;; The next fasl object of p, read from path. Bad fasl data after a
  ;; good header (cut short, junk, another Chez version) makes Chez
  ;; raise its own error. The guard turns it into ours, so the user
  ;; sees a bad file and not an internal error (Note [Bad interface
  ;; errors]). A real i/o error stays one: Chez's fasl format errors
  ;; are not i/o conditions (checked on 10.4.1: a cut file, junk, a
  ;; header alone).
  (define (read-fasl path p)
    (guard (c [(i/o-error? c) (raise c)]
              [else
               (error 'read-fasl
                      (format "~a: not a backend interface (~a)" path (chez-message c)))])
      (fasl-read p)))

  ;; What Chez says for c, without its "Exception in WHO: " head.
  (define (chez-message c)
    (let* ([s (call-with-string-output-port (lambda (out) (display-condition c out)))]
           [len (string-length s)])
      (let loop ([i 0])
        (cond
          [(> (+ i 2) len) s]
          [(string=? (substring s i (+ i 2)) ": ") (substring s (+ i 2) len)]
          [else (loop (+ i 1))]))))

  ;; Does the file at path start as Chez fasl data does? fasl-read
  ;; on other data raises a Chez error that names no interface.
  (define (fasl-file? path)
    (call-with-binary-input-file path
      (lambda (p)
        (for-all (lambda (b)
                   (let ([x (get-u8-opt p)])
                     (and x (= x b))))
                 fasl-head))))

  ;; The first bytes of a fasl file: 4 zeros and "chez".
  (define fasl-head '(0 0 0 0 99 104 101 122))

  ;; Raises unless n is iface-version.
  (define (check-version path n)
    (unless (= n iface-version)
      (let ([msg (format "~a: backend interface version ~a, this vhc-backend reads ~a"
                         path n iface-version)])
        (error 'check-version (string-append msg ": compile the module again")))))

  ;; Raises unless x is the iface of unit and module.
  (define (check-module path x unit module)
    (let ([u (iface:iface-unit x)]
          [m (iface:iface-module x)])
      (unless (and (string=? u unit) (string=? m module))
        (error 'check-module
               (format "~a: backend interface of ~a:~a, expected ~a:~a"
                       path u m unit module)))))

  #| Note [Bad interface errors]

  A bad .vbi is a problem a user can hit, but the readers raise it
  with error, as Chez's own reads do. So that a tool can tell it from
  a bug, each such error has the whole text as its message, starting
  with the path, and no irritants: "PATH: not a backend interface",
  "PATH: backend interface version …". vhc-backend iface prints such
  a message as it is, and anything else as an internal error. Keep
  new reader errors to this shape.
  |#

  ;; Is c the error of a bad .vbi (Note [Bad interface errors]): a
  ;; message with no irritants?
  (define (bad-iface-error? c)
    (and (message-condition? c)
         (not (and (irritants-condition? c) (pair? (condition-irritants c))))))

  ;;; Uids and hashes

  #| Note [Record uids]

  D102: a constructor's record type has a nongenerative uid,
  RTD%HASH, where RTD is the con's rtd-symbol (U:M.C%rtd, see Note
  [Mangled names] in (vhc backend names)). The same data type gives
  the same uid on a reload, a changed one a new uid. So HASH covers
  what makes the record: the con's name and, for each worker argument
  (REPARG), its TYPE, REP and STRICT mark. A change from Int to Bool keeps the reps
  but changes the uid. The tag is not in it: a reordered constructor
  keeps its record type, and the tag table maps it to the new tag.

  The text hashed is the Core printer's canonical text (§6.1) of the
  name and of each REPARG, separated by a space. Local serials in the
  types are canonical per entry (§6.1), so an unchanged decl gives the
  same text.
  |#

  ;; The uid of con's record type (Note [Record uids]). con is a Core
  ;; con with an e name and at least one REPARG: a nullary con is a tag,
  ;; it has no record.
  (define (con-uid con)
    (let ([name (core:con-name con)]
          [args (core:con-repargs con)])
      (when (null? args)
        (error 'con-uid "nullary constructor has no record" name))
      (match name
        [(core:e _ _ _)
         (string-append (symbol->string (rtd-symbol name)) "%"
                        (hash-hex (fnv1a-64 (string->utf8 (con-text name args)))))]
        [(core:l _ _) (error 'con-uid "local constructor name" name)])))

  ;; The canonical text of name and args (Note [Record uids]).
  (define (con-text name args)
    (call-with-string-output-port
      (lambda (out)
        (print-name out name)
        (for-each (lambda (a) (put-char out #\space) (print-reparg out a)) args))))

  ;; The 64-bit FNV-1a hash of bv, an exact integer. See Note [FNV-1a in
  ;; fixnums].
  (define (fnv1a-64 bv)
    (let ([len (bytevector-length bv)])
      (let loop ([i 0] [hi #xcbf29ce4] [lo #x84222325])
        (cond
          [(= i len) (+ (* hi #x100000000) lo)]
          [else
           (let* ([x (bitwise-xor lo (bytevector-u8-ref bv i))]
                  [xp (* x 435)]
                  [hi2 (bitwise-and (+ (* hi 435)
                                       (* (bitwise-and x #xffffff) 256)
                                       (quotient xp #x100000000))
                                    #xffffffff)])
             (loop (+ i 1) hi2 (bitwise-and xp #xffffffff)))]))))

  ;; The 128-bit FNV-1a hash of bv, an exact integer. Plain bignums,
  ;; not the fixnum trick of fnv1a-64: the input is one short string per
  ;; static form.
  (define (fnv1a-128 bv)
    (let ([prime (+ (expt 2 88) #x13b)]
          [mask (- (expt 2 128) 1)])
      (let loop ([i 0] [h #x6c62272e07bb014262b821756295c58d])
        (if (= i (bytevector-length bv))
            h
            (loop (+ i 1)
                  (bitwise-and (* (bitwise-xor h (bytevector-u8-ref bv i)) prime)
                               mask))))))

  ;; The runtime hash of names, the symbols (vhc runtime) exports
  ;; (Note [Runtime hash] in iface.chr): FNV-1a of the names, sorted,
  ;; each followed by a newline. The order of names does not matter.
  (define (runtime-fingerprint names)
    (let ([strs (list-sort string<? (map symbol->string names))])
      (fnv1a-64
       (string->utf8
        (call-with-string-output-port
          (lambda (out)
            (for-each (lambda (s) (put-string out s) (put-char out #\newline)) strs)))))))

  ;; The names (vhc runtime) exports. library-exports needs the library
  ;; loaded, so this loads it first. compile and run both read them
  ;; (Note [Runtime hash] in iface.chr).
  (define (load-runtime-exports!)
    (environment '(vhc runtime))
    (library-exports '(vhc runtime)))

  ;; h as 16 lower-case hex digits, zero-padded. h < 2^64.
  (define (hash-hex h)
    (let ([s (string-downcase (number->string h 16))])
      (string-append (make-string (- 16 (string-length s)) #\0) s)))

  ;;; Inputs

  ;; A .vcore as read: the hash of its bytes (core_hash), and the
  ;; reader's value and diags.
  (define-record-type input
    (fields hash value diags)
    (sealed #t))

  ;; Reads the .vcore at path once: hashes the bytes, decodes them and
  ;; parses the text. The hash comes first, so the bytes can go once
  ;; decoded. Bad UTF-8 raises, with the port named path.
  (define (read-core path)
    (let* ([bv (read-file->bytevector path)]
           [hash (fnv1a-64 bv)]
           [text (bytevector->string/strict bv path)])
      (let-values ([(v diags) (read-core-text path text)])
        (make-input hash v diags))))

  ;;; Text

  #| Note [Interface text]

  vhc-backend iface prints a .vbi as text, for people and tests. One
  s-expression per line, Chez can read each one:

    (vhc-iface 3)
    (iface "main" "M" 1 #xaf63dc4c8601ec8c #x0123456789abcdef #f)
                     ; unit module level core_hash runtime capi
    (binder "f" (fun 2) lifted #t)
    (tycon "T" data ((dcon "A" 1 () tag) (dcon "B" 2 ((cfield lifted #t)) (record "…"))))
    (ref (dep "ghc-internal" "GHC.Internal.Base") #t)
    (static #x1f2e3d4c5b6a7988 #x0123456789abcdef "$static:0")
                     ; k1 k2 top

  The heads and field order are the schema's. Names, reps and deps
  are Core's text (§6.1). Not canonical: nothing reads it back. One
  match per schema type with no else, as in (vhc core print), so a
  new constructor in iface.chr fails make check here.
  |#

  ;; Writes x to out as text, one line each: the format record, the
  ;; iface fields, then each binder, tycon, ref and static. See Note
  ;; [Interface text].
  (define (print-iface out x)
    (put-string out "(vhc-iface ")
    (put-int! out iface-version)
    (put-string out ")\n")
    (match x
      [(iface:iface unit module level core-hash runtime binders tycons refs statics capi?)
       (put-string out "(iface ")
       (put-string-atom! out unit)
       (put-char out #\space)
       (put-string-atom! out module)
       (put-char out #\space)
       (put-int! out level)
       (put-string out " #x")
       (put-string out (hash-hex core-hash))
       (put-string out " #x")
       (put-string out (hash-hex runtime))
       (put-char out #\space)
       (put-bool! out capi?)
       (put-string out ")\n")
       (for-each (lambda (b) (print-binder out b) (newline out)) binders)
       (for-each (lambda (t) (print-tycon out t) (newline out)) tycons)
       (for-each (lambda (r) (print-ref out r) (newline out)) refs)
       (for-each (lambda (st) (print-static out st) (newline out)) statics)]))

  (define (print-binder out x)
    (match x
      [(iface:binder occ kind rep exported?)
       (put-string out "(binder ")
       (put-string-atom! out occ)
       (put-char out #\space)
       (print-kind out kind)
       (put-char out #\space)
       (print-rep out rep)
       (put-char out #\space)
       (put-bool! out exported?)
       (put-char out #\))]))

  (define (print-kind out x)
    (match x
      [(iface:fun n)
       (put-string out "(fun ")
       (put-int! out n)
       (put-char out #\))]
      [(iface:caf) (put-string out "caf")]
      [(iface:static_con con)
       (put-string out "(static_con ")
       (print-name out con)
       (put-char out #\))]
      [(iface:static_pap n)
       (put-string out "(static_pap ")
       (put-int! out n)
       (put-char out #\))]
      [(iface:unlifted) (put-string out "unlifted")]))

  (define (print-tycon out x)
    (match x
      [(iface:tycon occ dkind dcons)
       (put-string out "(tycon ")
       (put-string-atom! out occ)
       (put-char out #\space)
       (print-dkind out dkind)
       (put-string out " (")
       (print-spaced out print-dcon dcons)
       (put-string out "))")]))

  (define (print-dkind out x)
    (match x
      [(iface:data) (put-string out "data")]
      [(iface:newtype) (put-string out "newtype")]
      [(iface:class) (put-string out "class")]
      [(iface:prim) (put-string out "prim")]))

  (define (print-dcon out x)
    (match x
      [(iface:dcon occ tag cfields repr)
       (put-string out "(dcon ")
       (put-string-atom! out occ)
       (put-char out #\space)
       (put-int! out tag)
       (put-string out " (")
       (print-spaced out print-cfield cfields)
       (put-string out ") ")
       (print-repr out repr)
       (put-char out #\))]))

  (define (print-cfield out x)
    (match x
      [(iface:cfield rep strict?)
       (put-string out "(cfield ")
       (print-rep out rep)
       (put-char out #\space)
       (put-bool! out strict?)
       (put-char out #\))]))

  (define (print-repr out x)
    (match x
      [(iface:tag) (put-string out "tag")]
      [(iface:record uid)
       (put-string out "(record ")
       (put-string-atom! out uid)
       (put-char out #\))]
      [(iface:box) (put-string out "box")]
      [(iface:pair) (put-string out "pair")]
      [(iface:nil) (put-string out "nil")]
      [(iface:erased) (put-string out "erased")]))

  (define (print-ref out x)
    (match x
      [(iface:ref dep static?)
       (put-string out "(ref ")
       (print-dep out dep)
       (put-char out #\space)
       (put-bool! out static?)
       (put-char out #\))]))

  (define (print-static out x)
    (match x
      [(iface:static k1 k2 top)
       (put-string out "(static #x")
       (put-string out (hash-hex k1))
       (put-string out " #x")
       (put-string out (hash-hex k2))
       (put-char out #\space)
       (put-string-atom! out top)
       (put-char out #\))]))

  ;; Writes each x of xs with print-x, a space between two.
  (define (print-spaced out print-x xs)
    (unless (null? xs)
      (print-x out (car xs))
      (for-each (lambda (x) (put-char out #\space) (print-x out x)) (cdr xs)))))
