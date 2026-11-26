;;; The backend interface file, .vbi (spec §9.2, D194): write and read
;;; it, and the hashes that go in it. The schema is vhc/chr/iface.chr.
(library (vhc backend iface)
  (export
    ;; Files
    iface-version write-iface! read-iface
    ;; Uids and hashes
    con-uid fnv1a-64 hash-hex)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc core print) print-name print-reparg)
          (only (vhc backend names) rtd-symbol)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types iface) iface:))

  #| Note [Untyped fasl]

  fasl-read gives an untyped value (any). The type predicate of the
  schema checks the head constructor, then unsafe-cast gives the value
  its type. read-iface does it twice, once per fasl object: the one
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
  (define iface-version 1)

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

  ;; The iface of unit and module in the file at path. Raises when the
  ;; file is not a backend interface, has another version, is the
  ;; interface of another module or has data after the body. See Note
  ;; [Untyped fasl].
  (define (read-iface path unit module)
    (call-with-binary-input-file path
      (lambda (p)
        (let ([v (fasl-read p)])
          (unless (iface:format-type? v)
            (error 'read-iface (format "~a: not a backend interface" path)))
          (check-version path (iface:vhc-iface-version (unsafe-cast v)))
          (let ([w (fasl-read p)])
            (unless (iface:iface-type? w)
              (error 'read-iface (format "~a: backend interface with no body" path)))
            (let ([x (unsafe-cast w)])
              (check-module path x unit module)
              (when (get-u8-opt p)
                (error 'read-iface
                       (format "~a: data after the backend interface" path)))
              x))))))

  ;; Raises unless n is iface-version.
  (define (check-version path n)
    (unless (= n iface-version)
      (let ([msg (format "~a: backend interface version ~a, this vhc-backend reads ~a"
                         path n iface-version)])
        (error 'read-iface (string-append msg ": compile the module again")))))

  ;; Raises unless x is the iface of unit and module.
  (define (check-module path x unit module)
    (let ([u (iface:iface-unit x)]
          [m (iface:iface-module x)])
      (unless (and (string=? u unit) (string=? m module))
        (error 'read-iface
               (format "~a: backend interface of ~a:~a, expected ~a:~a"
                       path u m unit module)))))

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

  ;; h as 16 lower-case hex digits, zero-padded. h < 2^64.
  (define (hash-hex h)
    (let ([s (string-downcase (number->string h 16))])
      (string-append (make-string (- 16 (string-length s)) #\0) s))))
