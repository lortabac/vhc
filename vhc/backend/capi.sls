;;; C stubs (spec §5.5, D61): the C file of a module's capi entries
;;; and foreign exports. vhc-backend compile writes it next to the .so.
;;; See Notes [capi stubs] and [Export stubs].
(library (vhc backend capi)
  (export capi-stub-text capi-c-type ctype-c-type capi-header-ok? c-identifier?
          reserved-c-name? same-capi? c-leaves)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc backend names) capi-c-name export-slot-name)
          (only (vhc backend rep) flat-reps rep=?)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types ir) ir:))

  #| Note [capi stubs]

  A `foreign import capi` names a C function or macro, and a header.
  Chez can't call a macro, and the header's prototype may not be the
  ABI we guess. So, like GHC, we write a C wrapper per capi entry (Note
  [capi calls] in (vhc backend lower)) and call the wrapper with a
  plain ccall. The wrappers of a module go in <out>/<unit>/<Module>.capi.c
  (Note [Object layout] in (vhc backend names)). vhc-backend never
  runs cc: the package build compiles the stubs into the unit's C
  library.

  The text:

    /* C stubs of UNIT:MODULE, written by vhc-backend. Do not edit. */
    #ifndef _GNU_SOURCE
    #define _GNU_SOURCE 1
    #endif
    #include <stdint.h>
    #include <stdlib.h>           only with foreign exports
    #include "H"                  one per distinct header, in K order
    void errorBelch(const char *s, ...);    only with foreign exports

    int32_t vhc_capi_…_0(int32_t a1, int64_t a2)
    {
      return (int32_t)(fcntl(a1, a2));
    }

    the export stubs (Note [Export stubs])

  A blank line goes before each wrapper and each export stub. The
  file ends with an LF. A module with no capi entry and no foreign
  export has no stub.

  - A function (isfun #t) is called with a1 … an. This works for a
    macro too (S_ISDIR). A value (isfun #f) is read: `return
    (T)(SEEK_END);`. A value has no args.
  - No result: the call (or the read) is a statement, as GHC does.
  - The result is cast to its type. That is a no-op for numbers, and
    it avoids a warning when a function returns `const char *`. Args
    are not cast: C converts them to the prototype's types.
  - C types come from the reps, with <stdint.h> names: int and int64
    are int64_t, word and word64 uint64_t, the narrow ones their
    width, addr and unlifted `void *`, float and double themselves.
    These are the types foreign-call passes ((vhc runtime ffi)), so
    both sides agree on the ABI. No HsFFI.h: then the stub needs no
    GHC include dir. No `const`: we have no CTYPE info.
  - `_GNU_SOURCE` comes first. GHC's stubs get it from Rts.h. HsBase.h
    needs it (it uses environ), and it must be set before the first
    system header, <stdint.h> included.
  - An entry with no header gets no include, as GHC does.

  Differences from GHC: one wrapper per distinct entry, not per
  import, named vhc_capi_… (GHC: ghc_wrapper_N_…); stdint types, not
  CTYPE names; result casts; this prelude instead of Rts.h; only the
  import's header, no CTYPE headers.

  The text depends only on the IR module, so the same module gives
  the same bytes. A unit or module can't have `/` (check-part), so it
  can't end the comment.

  The header goes inside `#include "…"`, so it must be printable ASCII
  with no `"` or `\` (capi-header-ok?). Lowering gives a diag for
  another one; the IR lint checks it again.
  |#

  #| Note [Export stubs]

  A `foreign export ccall "N" f :: T` (an fexport_entry of the IR
  module, ir.chr) is a C function N in the module's stub, as GHC's
  _stub.c has. C code calls N; N calls the Haskell side through a
  slot, a global function pointer that the runtime fills when the
  module and the library are both loaded. Entry K, args A1 … An,
  result R:

    R (*vhc_export_…_K)(A1, …, An) = 0;

    R N(A1 a1, …, An an)
    {
      if (vhc_export_…_K == 0) {
        errorBelch("%s: foreign export called before the Haskell side is loaded", "N");
        exit(1);
      }
      return vhc_export_…_K(a1, …, an);
    }

  - The slot is not static, so the runtime finds it by name (Note
    [capi names] in (vhc backend names)).
  - C types: capi-c-type of a c_rep; int64_t for c_bool (GHC's
    HsBool is an StgInt). A void result is a plain call, no return.
    No args give (void) in the slot type and in N.
  - errorBelch is the seed's (vhcrts.c), so the library must link
    the seed, as every libvhc-*.so does (tools/native-lib.sh). Its
    prototype here is compatible with Rts.h's.
  - Not GHC's: no Hs* types and no Rts.h, no _stub.h header, no
    constructor that registers a stable pointer. The top keeps the
    closure alive, and the slot stands for GHC's &f_closure.
  |#

  ;; The stub of the IR module m, or none when it has no capi entries
  ;; and no foreign exports.
  (define (capi-stub-text m)
    (let ([es (ir:module-capis m)]
          [xs (ir:module-fexports m)])
      (if (and (null? es) (null? xs))
          none
          (some (call-with-string-output-port
                 (lambda (out) (put-stub! out m es xs)))))))

  (define (put-stub! out m es xs)
    (let ([unit (ir:module-unit m)]
          [mname (ir:module-module m)]
          [exports? (pair? xs)])
      (put-string out (string-append "/* C stubs of " unit ":" mname
                                     ", written by vhc-backend. Do not edit. */\n"))
      (put-string out "#ifndef _GNU_SOURCE\n#define _GNU_SOURCE 1\n#endif\n")
      (put-string out "#include <stdint.h>\n")
      (when exports?
        (put-string out "#include <stdlib.h>\n"))
      (for-each (lambda (h) (put-string out (string-append "#include \"" h "\"\n")))
                (stub-headers es))
      (when exports?
        (put-string out "void errorBelch(const char *s, ...);\n"))
      (for-each (lambda (e k)
                  (put-string out "\n")
                  (put-wrapper! out (capi-c-name unit mname k) e))
                es
                (iota (length es)))
      (for-each (lambda (x k)
                  (put-string out "\n")
                  (put-export! out (export-slot-name unit mname k) x))
                xs
                (iota (length xs)))))

  ;; Writes the slot `slot` and the C function of foreign export x
  ;; (Note [Export stubs]).
  (define (put-export! out slot x)
    (let* ([args (map ctype-c-type (ir:fexport_entry-args x))]
           [params (map (lambda (i) (string-append "a" (number->string (+ i 1))))
                        (iota (length args)))]
           [r (ir:fexport_entry-res x)]
           [res (if r (ctype-c-type r) "void")]
           [name (ir:fexport_entry-cname x)])
      (put-string out (string-append res " (*" slot ")("))
      (if (null? args) (put-string out "void") (put-joined! out args))
      (put-string out ") = 0;\n\n")
      (put-string out (string-append res " " name "("))
      (if (null? args)
          (put-string out "void")
          (put-joined! out (map (lambda (t p) (string-append t " " p)) args params)))
      (put-string out ")\n{\n")
      (put-string out (string-append "  if (" slot " == 0) {\n"))
      (put-string out (string-append "    errorBelch(\"%s: foreign export called before"
                                     " the Haskell side is loaded\", \"" name "\");\n"))
      (put-string out "    exit(1);\n  }\n  ")
      (when r
        (put-string out "return "))
      (put-string out (string-append slot "("))
      (put-joined! out params)
      (put-string out ");\n}\n")))

  ;; The C type of the foreign export C type t.
  (define (ctype-c-type t)
    (match t
      [(ir:c_rep r) (capi-c-type r)]
      [(ir:c_bool) "int64_t"]))

  ;; The distinct headers of es, in first-use order.
  (define (stub-headers es)
    (reverse
     (fold-left (lambda (acc e)
                  (let ([h (ir:capi_entry-header e)])
                    (cond
                      [(not h) acc]
                      [(some? (memp (lambda (x) (string=? x h)) acc)) acc]
                      [else (cons h acc)])))
                '()
                es)))

  ;; The wrapper of entry e, named name.
  (define (put-wrapper! out name e)
    (let* ([args (ir:capi_entry-args e)]
           [params (map (lambda (i) (string-append "a" (number->string (+ i 1))))
                        (iota (length args)))]
           [res (ir:capi_entry-res e)]
           [label (ir:capi_entry-label e)])
      (put-string out (string-append (if res (capi-c-type res) "void") " " name "("))
      (if (null? args)
          (put-string out "void")
          (put-joined! out (map (lambda (r p) (string-append (capi-c-type r) " " p))
                                args params)))
      (put-string out ")\n{\n  ")
      (when res
        (put-string out (string-append "return (" (capi-c-type res) ")(")))
      (put-string out label)
      (when (ir:capi_entry-isfun e)
        (put-string out "(")
        (put-joined! out params)
        (put-string out ")"))
      (put-string out (if res ");\n}\n" ";\n}\n"))))

  ;; Writes the strings of xs, with ", " between them.
  (define (put-joined! out xs)
    (unless (null? xs)
      (put-string out (car xs))
      (for-each (lambda (x) (put-string out ", ") (put-string out x)) (cdr xs))))

  ;; Is a the same entry as b? Reps by rep=?.
  (define (same-capi? a b)
    (and (string=? (ir:capi_entry-label a) (ir:capi_entry-label b))
         (opt-string=? (ir:capi_entry-header a) (ir:capi_entry-header b))
         (eq? (ir:capi_entry-isfun a) (ir:capi_entry-isfun b))
         (= (length (ir:capi_entry-args a)) (length (ir:capi_entry-args b)))
         (for-all rep=? (ir:capi_entry-args a) (ir:capi_entry-args b))
         (opt-rep=? (ir:capi_entry-res a) (ir:capi_entry-res b))))

  (define (opt-string=? a b)
    (cond
      [(and a b) (string=? a b)]
      [else (and (not a) (not b))]))

  (define (opt-rep=? a b)
    (cond
      [(and a b) (rep=? a b)]
      [else (and (not a) (not b))]))

  ;; The C side of the reps: the non-zero leaves of their flat reps,
  ;; in order (Note [capi calls] in (vhc backend lower)).
  (define (c-leaves reps)
    (filter (lambda (r) (not (core:zero? r)))
            (fold-right (lambda (r acc) (append (flat-reps r) acc)) '() reps)))

  ;; The C type of a value of the non-zero leaf rep r.
  (define (capi-c-type r)
    (match r
      [(core:int) "int64_t"]
      [(core:int8) "int8_t"]
      [(core:int16) "int16_t"]
      [(core:int32) "int32_t"]
      [(core:int64) "int64_t"]
      [(core:word) "uint64_t"]
      [(core:word8) "uint8_t"]
      [(core:word16) "uint16_t"]
      [(core:word32) "uint32_t"]
      [(core:word64) "uint64_t"]
      [(core:addr) "void *"]
      [(core:unlifted) "void *"]
      [(core:float) "float"]
      [(core:double) "double"]
      [(core:lifted) (error 'capi-c-type "lifted capi arg or result")]
      [(core:zero) (error 'capi-c-type "can't happen: a zero rep")]
      [(core:tuple _) (error 'capi-c-type "can't happen: a tuple rep" r)]
      [(core:sum _) (error 'capi-c-type "can't happen: a sum rep" r)]))

  ;; Can h go inside `#include "…"`: not empty, printable ASCII, no `"`
  ;; and no `\`?
  (define (capi-header-ok? h)
    (and (> (string-length h) 0)
         (for-all (lambda (c)
                    (and (char<=? #\space c #\~)
                         (not (char=? c #\"))
                         (not (char=? c #\\))))
                  (string->list h))))

  ;; Does s start with a C prefix that only stubs may use, vhc_capi_ or
  ;; vhc_export_ (Note [capi names] in (vhc backend names))?
  (define (reserved-c-name? s)
    (exists (lambda (p)
              (and (>= (string-length s) (string-length p))
                   (string=? (substring s 0 (string-length p)) p)))
            '("vhc_capi_" "vhc_export_")))

  ;; Is s a C identifier: an ASCII letter or `_`, then letters, digits
  ;; and `_`?
  (define (c-identifier? s)
    (and (> (string-length s) 0)
         (let ([c0 (string-ref s 0)])
           (not (char<=? #\0 c0 #\9)))
         (for-all (lambda (c)
                    (or (char<=? #\a c #\z) (char<=? #\A c #\Z) (char<=? #\0 c #\9)
                        (char=? c #\_)))
                  (string->list s)))))
