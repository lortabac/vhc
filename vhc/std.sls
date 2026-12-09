;;; Trusted names for checked code (spec §2.3, D127, D128, D129).
;;; The checker declares the types of these names and doesn't check
;;; this library. Each export's comment gives its type.
;;; These are plain procedures, not macros: Chez inlines the small ones
;;; across libraries at optimize-level 2.
(library (vhc std)
  (export
    ;; Pairs
    pair fst snd
    ;; Optional values
    some none some? hashtable-lookup
    ;; Escape hatch
    unsafe-cast
    ;; Reading data
    datum-symbol datum-number datum-string datum-char datum-pair
    datum-vector datum-annotation datum-null? datum-true? datum-false?
    ;; Ports
    get-char-opt lookahead-char-opt get-line-opt get-u8-opt
    get-datum/eof eof-datum? get-annotated-datum-opt read-file->string
    read-file->bytevector call-with-binary-input-file
    call-with-binary-output-file bytevector->string/strict
    ;; Files
    ensure-directory!
    ;; The running Chez
    library-imports self-executable-path
    ;; Source positions
    lexical-error-position path->sfd)
  (import (chezscheme))

  #| Note [Values that can be #f]

  An opt uses #f for "missing". So a value that can itself be #f (a
  bool, an opt, a datum) can't go in an opt: you can't tell "missing"
  from "false". Two places here hit this:

  - get-datum/eof returns a datum, and the text "#f" reads as the datum
    #f. So it gives the EOF object as is, not an opt. Test it with
    eof-datum?. The datum readers give none on it.
  - hashtable-lookup gives #f on a miss. A stored #f looks the same.
  |#

  ;;; Pairs

  ;; pair : α β → pair(α, β). Same as cons.
  (define (pair x y) (cons x y))

  ;; fst : pair(α, β) → α. Same as car.
  (define (fst p) (car p))

  ;; snd : pair(α, β) → β. Same as cdr.
  (define (snd p) (cdr p))

  ;;; Optional values

  ;; some : α → opt(α). The identity.
  (define (some x) x)

  ;; none : opt(α). A value, not a function: #f.
  (define none #f)

  ;; some? : opt(α) → bool. For predicates: (some? (memq x xs)).
  (define (some? x) (if x #t #f))

  ;; hashtable-lookup : hashtable(κ, ν) κ → opt(ν). #f on a miss.
  ;; Don't store a value that can be #f: it reads as a miss. See Note
  ;; [Values that can be #f]. For a set use hashtable-contains?.
  (define (hashtable-lookup h k) (hashtable-ref h k none))

  ;;; Escape hatch

  ;; unsafe-cast : α → β. The identity. Each call is a hole in the
  ;; checking: the only way in and out of any.
  (define (unsafe-cast x) x)

  ;;; Reading data
  ;;; For code that reads s-expressions (sources, schemas). Each reader
  ;;; gives none when the datum is something else, the EOF object
  ;;; included.

  ;; datum-symbol : datum → opt(symbol).
  (define (datum-symbol d) (if (symbol? d) (some d) none))

  ;; datum-number : datum → opt(number).
  (define (datum-number d) (if (number? d) (some d) none))

  ;; datum-string : datum → opt(string).
  (define (datum-string d) (if (string? d) (some d) none))

  ;; datum-char : datum → opt(char).
  (define (datum-char d) (if (char? d) (some d) none))

  ;; datum-pair : datum → opt(pair(datum, datum)). Not on '().
  (define (datum-pair d) (if (pair? d) (some d) none))

  ;; datum-vector : datum → opt(vector(datum)). For quoted vectors.
  (define (datum-vector d) (if (vector? d) (some d) none))

  ;; datum-annotation : datum → opt(annotation). The parts of an
  ;; annotated datum are annotations, but not all of them: 'x reads as
  ;; (quote <annotation of x>), with a bare quote.
  (define (datum-annotation d) (if (annotation? d) (some d) none))

  ;; datum-null? : datum → bool. True on '().
  (define (datum-null? d) (null? d))

  ;; datum-true? : datum → bool. True on #t.
  (define (datum-true? d) (eq? d #t))

  ;; datum-false? : datum → bool. True on #f.
  (define (datum-false? d) (eq? d #f))

  ;;; Ports
  ;;; Chez's reads give an EOF object at the end. These give none.

  ;; get-char-opt : textual_port → opt(char).
  (define (get-char-opt port)
    (let ([c (get-char port)])
      (if (eof-object? c) none (some c))))

  ;; lookahead-char-opt : textual_port → opt(char). Reads nothing.
  (define (lookahead-char-opt port)
    (let ([c (lookahead-char port)])
      (if (eof-object? c) none (some c))))

  ;; get-line-opt : textual_port → opt(string). The line has no newline.
  (define (get-line-opt port)
    (let ([s (get-line port)])
      (if (eof-object? s) none (some s))))

  ;; get-u8-opt : binary_port → opt(number).
  (define (get-u8-opt port)
    (let ([b (get-u8 port)])
      (if (eof-object? b) none (some b))))

  ;; get-datum/eof : textual_port → datum. The datum may be the EOF
  ;; object: test it with eof-datum? first. Not an opt, see Note [Values
  ;; that can be #f]. Chez also reads the text #!eof as the end, but
  ;; in #!r6rs mode (how .sls files are read) it's a syntax error.
  (define (get-datum/eof port) (get-datum port))

  ;; eof-datum? : datum → bool. True on the EOF object.
  (define (eof-datum? d) (eof-object? d))

  ;; get-annotated-datum-opt : textual_port sfd number
  ;;                           → values(opt(annotation), number).
  ;; Reads one datum with source info, as Chez's get-datum/annotations.
  ;; pos is the character position of the port in the file of sfd. The
  ;; second value is the position to pass to the next call. Positions
  ;; count characters, not bytes. Raises on bad syntax. As for
  ;; get-datum/eof, #!eof ends the input, or is a syntax error in #!r6rs
  ;; mode.
  (define (get-annotated-datum-opt port sfd pos)
    (let-values ([(x next) (get-datum/annotations port sfd pos)])
      (values (if (eof-object? x) none (some x)) next)))

  ;; read-file->string : string → string. The whole file, read as UTF-8.
  ;; An empty file gives "". Line ends are kept as they are. A leading
  ;; BOM is dropped. Raises an i/o condition on a missing file or bad
  ;; UTF-8.
  (define (read-file->string path)
    (let ([p (open-file-input-port path (file-options) (buffer-mode block)
                                   (make-transcoder (utf-8-codec) (eol-style none)
                                                    (error-handling-mode raise)))])
      ;; call-with-port doesn't close the port on an error, so close it
      ;; here and raise again.
      (guard (c [else (close-port p) (raise c)])
        (let ([s (get-string-all p)])
          (close-port p)
          (if (eof-object? s) "" s)))))

  ;; read-file->bytevector : string → bytevector. The whole file. An
  ;; empty file gives #vu8(). Raises an i/o condition on a missing file.
  (define (read-file->bytevector path)
    (call-with-binary-input-file path
      (lambda (p)
        (let ([bv (get-bytevector-all p)])
          (if (eof-object? bv) (bytevector) bv)))))

  ;; bytevector->string/strict : bytevector string → string. The bytes
  ;; read as UTF-8, as read-file->string reads a file: line ends kept,
  ;; a leading BOM dropped. On bad UTF-8 raises an i/o decoding
  ;; condition whose port is named name (say, the file the bytes came
  ;; from), as read-file->string's. utf8->string would replace bad
  ;; bytes silently.
  (define (bytevector->string/strict bv name)
    (let ([p (open-bytevector-input-port bv
                                         (make-transcoder (utf-8-codec) (eol-style none)
                                                          (error-handling-mode raise)))])
      (set-port-name! p name)
      (let ([s (get-string-all p)])
        (if (eof-object? s) "" s))))

  ;; call-with-binary-input-file : string (fun (binary_port) α) → α.
  ;; Opens the file for binary reading, calls f, closes the port. On an
  ;; error the port is closed too and the condition raised again.
  (define (call-with-binary-input-file path f)
    (let ([p (open-file-input-port path (file-options) (buffer-mode block))])
      (guard (c [else (close-port p) (raise c)])
        (let ([x (f p)])
          (close-port p)
          x))))

  ;; call-with-binary-output-file : string (fun (binary_port) α) → α.
  ;; As call-with-binary-input-file, for writing. An existing file is
  ;; replaced.
  (define (call-with-binary-output-file path f)
    (let ([p (open-file-output-port path (file-options no-fail) (buffer-mode block))])
      (guard (c [else (close-port p) (raise c)])
        (let ([x (f p)])
          (close-port p)
          x))))

  ;;; Files

  ;; ensure-directory! : string → void. Makes the directory path and
  ;; its missing parents, as mkdir -p. Does nothing if it is already a
  ;; directory. Raises if it can't, say when a file is in the way. If
  ;; mkdir fails because another process made the directory meanwhile,
  ;; that is fine too.
  (define (ensure-directory! path)
    (unless (or (string=? path "") (file-directory? path))
      (let ([parent (path-parent path)])
        (unless (string=? parent path)
          (ensure-directory! parent)))
      (guard (c [(file-directory? path) (void)])
        (mkdir path))))

  ;;; The running Chez
  ;;; For vhc-link. Neither can be written in checked code: one needs
  ;;; the library-requirements-options syntax, the other a
  ;;; foreign-procedure.

  ;; library-imports : (list symbol) → (list (list symbol)). The
  ;; libraries that lib imports directly, as names. Chez gives a name
  ;; with its version, ((rnrs (6)) for (rnrs)): the version is dropped.
  ;; lib must be loaded (its visit info is enough).
  (define (library-imports lib)
    (map (lambda (name) (filter symbol? name))
         (library-requirements lib (library-requirements-options import))))

  ;; self-executable-path : () → opt(string). The path of the program
  ;; this process runs (readlink of /proc/self/exe, Linux): the Chez
  ;; binary, symlinks resolved. none when it can't be read, or is not
  ;; UTF-8.
  (define (self-executable-path)
    ;; Any raise is none: load-shared-object or foreign-procedure fail
    ;; on a system with no readlink in the process, and the caller only
    ;; needs to know there is no path.
    (guard (c [else none])
      (load-shared-object #f)
      (let* ([readlink (foreign-procedure "readlink" (string u8* size_t) ssize_t)]
             [buf (make-bytevector 4096)]
             [n (readlink "/proc/self/exe" buf 4096)])
        (if (and (> n 0) (< n 4096))
            (let ([bv (make-bytevector n)])
              (bytevector-copy! buf 0 bv 0 n)
              (let ([s (utf8->string bv)])
                (if (bytevector=? (string->utf8 s) bv) (some s) none)))
            none))))

  ;;; Source positions

  ;; lexical-error-position : condition → opt(number). Where Chez's
  ;; reader found a syntax error, as a reader position: the start of
  ;; the bad token, or its end when Chez says so ("(1 . )" gives the
  ;; end of the ")", just after it). none if c has no position.
  ;; Uses $src-condition, a Chez internal: tests/unit/std.ss checks it.
  (define (lexical-error-position c)
    (let ([s (find ($primitive $src-condition?) (simple-conditions c))])
      (if s
          (let ([src (($primitive $src-condition-src) s)])
            (cond
              [(not (source-object? src)) none]
              [(($primitive $src-condition-start) s) (some (source-object-bfp src))]
              [else (some (source-object-efp src))]))
          none)))

  ;; path->sfd : string → sfd. A source-file descriptor for path, for
  ;; get-annotated-datum-opt. Reads nothing: the checksum is 0, so
  ;; locate-source can't use it.
  (define (path->sfd path) (source-file-descriptor path 0)))
