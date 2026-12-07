;;; String literals, foreign calls and the RTS primcall entries (spec
;;; §8.3, §8.7, docs/runtime.md).
;;;
;;; A Core string literal ("foo"#, an Addr#) is an immobile bytevector
;;; with its bytes and a trailing NUL. Its Addr# is the address of the
;;; data. Literals never die: make-string-literal keeps each one in a
;;; runtime-wide list (Note [Literal registry]).
;;;
;;; A ccall is a procedure from foreign-call. It finds its target at
;;; its first call, not before: an rts: entry of the runtime if there
;;; is one (Note [RTS dispatch]), else the C function (Note [Foreign
;;; calls]).
;;;
;;; A label literal (&S) is a procedure from foreign-label. It finds
;;; the address at its first call (Note [Label literals]).
;;;
;;; A primcall of RTS label L is a call of rts:L (rts-symbol in (vhc
;;; backend names)). This library has the two panic entries.
;;;
;;; The runtime is checked --no-types, so this library can break a
;;; checker-only STYLE rule, and does:
;;; - top-level mutable variables: the literal registry, the foreign
;;;   procedure cache, the libc flag, the C finalizer makers and the
;;;   (vhc runtime) environment of the rts: lookup (with its flag).
;;;   M12 needs a lock on them;
;;; - guard in rts-value, so a missing (vhc runtime) leaves the C path
;;;   (Note [RTS dispatch]);
;;; - eval, to build a foreign-procedure form (Note [Foreign calls]);
;;; - reps and label kinds are symbols, not a sum type: codegen writes
;;;   them as quoted data;
;;; - the rts: names are not kebab-case: they are the RTS labels.
(library (vhc runtime ffi)
  (export
    ;; String literals
    make-string-literal string-literal-address
    ;; Foreign calls
    foreign-call foreign-procedure-for call-c-finalizer
    ;; Label literals
    foreign-label
    ;; C strings
    c-string->bytevector
    ;; RTS primcall entries
    rts:stg_paniczh rts:stg_absentErrorzh)
  (import (chezscheme) (vhc runtime prims) (vhc runtime exception))

  #| Note [Literal registry]

  GHC puts string literals in .rodata: they live forever, and an
  Addr# into one (plusAddr# on it, say) is always valid. We want the
  same. The Addr# is a plain integer: it doesn't keep the bytevector
  alive. So something else must.

  A module's top-level variable is not enough. cp0 drops a variable
  that only feeds an address, e.g.

    (define lits (vector (make-string-literal bv)))
    (define a (string-literal-address (vector-ref lits 0)))

  ends up with nothing holding the bytevector, and a dangles. So we
  keep every literal in one strong list, and liveness doesn't depend
  on what codegen emits. The cost: literals are never freed, and a
  reloaded module adds its literals again (live reload leaks them).
  |#

  ;; Every literal made so far. Only make-string-literal adds to it.
  (define literals '())

  ;; A new literal: an immobile bytevector with the bytes of bv and a
  ;; trailing 0. bv has no NUL at the end (Core's string literal).
  ;; Kept alive forever (Note [Literal registry]).
  (define (make-string-literal bv)
    (let* ([n (bytevector-length bv)]
           [lit (make-pinned-bytevector (+ n 1) 0)])
      (bytevector-copy! bv 0 lit 0 n)
      (set! literals (cons lit literals))
      lit))

  ;; The Addr# of the literal lit.
  (define (string-literal-address lit)
    (pinned-bytevector-address lit))

  ;;; Foreign calls

  #| Note [Foreign calls]

  (foreign-call NAME ARG-REPS RES-REP) is what codegen binds once per
  ccall signature of a module, at module load (Note [Prims] in (vhc
  backend codegen)). It gives a procedure that takes one arg
  per rep. Nothing is looked up yet, so a module with an import that
  this process can't resolve (debugBelch, say) still loads (D116).

  At the first call it looks for an rts: entry (Note [RTS dispatch]).
  If there is none, it asks foreign-procedure-for for the C function.
  That one:
  - checks the symbol with foreign-entry?. If it is missing, it calls
    (load-shared-object #f) once, so libc's symbols are seen, and
    checks again. Still missing: a Chez error "unresolved foreign
    symbol NAME". It is a link failure, not a Haskell exception;
  - builds `(foreign-procedure NAME (TYPE ...) RES)` as data and evals
    it. foreign-procedure is syntax with literal types, so it can't be
    called; written out here it would also make this library trusted.
    The first eval costs about 0.3 ms, the calls run as fast as a
    compiled foreign-procedure. eval needs the compiler: under petite
    (no compiler) the first call raises "compiler is not loaded";
  - caches the result by name and types, for the whole process. Two
    sites with the same signature share one procedure.

  The call site keeps its procedure in a local, so later calls skip
  the cache. Two threads that race on the first call write the
  hashtable at once, and hashtable-set! is not thread-safe. M12: lock.

  The compiler is there in M2 (dev packaging, the REPL), and spec
  §9.1's standalone packaging embeds scheme.boot too (D202), so eval
  works everywhere.

  M2 runs every call as unsafe (no __collect_safe). So a bytevector
  (unlifted) can go to C even if it is not pinned: no collection runs
  until the call returns. C must not keep the pointer. M4's safe calls
  need GHC's rule: pinned arrays only.
  |#

  ;; The Chez type of an arg of rep r (a symbol), or #f.
  (define (arg-type r)
    (case r
      [(int int64) 'integer-64]
      [(int8) 'integer-8]
      [(int16) 'integer-16]
      [(int32) 'integer-32]
      [(word word64) 'unsigned-64]
      [(word8) 'unsigned-8]
      [(word16) 'unsigned-16]
      [(word32) 'unsigned-32]
      [(addr) 'uptr]
      [(float) 'float]
      [(double) 'double]
      [(unlifted) 'u8*]
      [else #f]))

  ;; The Chez type of a result of rep r, or #f. void: the result has
  ;; no non-zero part.
  (define (result-type r)
    (case r
      [(void) 'void]
      [(unlifted) #f]
      [else (arg-type r)]))

  ;; The Chez type of each of reps. Raises on a rep that has none
  ;; (zero, lifted, tuple, sum, ...).
  ;; who names the caller.
  (define (arg-types who reps)
    (unless (list? reps)
      (error who "arg reps are not a list" reps))
    (map (lambda (r)
           (or (and (symbol? r) (arg-type r))
               (error who "bad arg rep" r)))
         reps))

  ;; The Chez type of result rep r. Raises if it has none. who names
  ;; the caller.
  (define (check-result-type who r)
    (or (result-type r)
        (error who "bad result rep" r)))

  ;; Raises unless name is a non-empty string. who names the caller.
  (define (check-name who name)
    (unless (and (string? name) (> (string-length name) 0))
      (error who "not a string, or empty" name)))

  ;; Has (load-shared-object #f) run yet?
  (define libc-loaded? #f)

  ;; Signature (name res . types) -> foreign procedure.
  (define foreign-procedures (make-hashtable equal-hash equal?))

  ;; Is the C symbol name there? If not, loads libc's symbols (once
  ;; per process) and checks again.
  (define (ensure-entry! name)
    (or (foreign-entry? name)
        (and (not libc-loaded?)
             (begin
               (load-shared-object #f)
               (set! libc-loaded? #t)
               (foreign-entry? name)))))

  ;; The foreign procedure of C function name with args of arg-reps
  ;; and result res-rep, built once per signature (Note [Foreign
  ;; calls]). Raises if name is not there.
  (define (foreign-procedure-for name arg-reps res-rep)
    (check-name 'foreign-procedure-for name)
    (let* ([types (arg-types 'foreign-procedure-for arg-reps)]
           [res (check-result-type 'foreign-procedure-for res-rep)]
           [key (cons name (cons res types))])
      (or (hashtable-ref foreign-procedures key #f)
          (begin
            (unless (ensure-entry! name)
              (errorf 'foreign-call "unresolved foreign symbol ~a" name))
            (let ([p (eval `(foreign-procedure ,name ,types ,res) (scheme-environment))])
              (hashtable-set! foreign-procedures key p)
              p)))))

  #| Note [RTS dispatch]

  base calls some RTS functions by ccall: rtsSupportsBoundThreads,
  getMonotonicNSec, rts_getThreadId... There is no C RTS, so the
  runtime has them as Scheme procedures named rts:L. At its first
  call, a foreign-call of label L looks up rts:L in (vhc runtime),
  the umbrella. If it is there, the call site keeps that procedure
  and never touches C: no foreign-entry?, no load-shared-object, no
  eval. Else it goes to C (Note [Foreign calls]). Codegen is the same
  either way.

  - The umbrella exports every rts: entry, so it's the one place to
    look. The entries live in several libraries (thread, stable,
    primops-float, rts...), and ffi can't import them: several of
    them import ffi. So the lookup is by name, through
    (environment '(vhc runtime)), made once at the first lookup and
    kept in rts-env.
  - If (vhc runtime) can't be loaded (a tool that has only some
    runtime libraries), the lookup remembers that and every call
    goes to C. libc calls still work; an rts:-only label then fails
    as "unresolved foreign symbol".
  - It runs at the first call, not when foreign-call is called. So a
    module still loads with anything missing (D116), and nothing asks
    for the umbrella while the runtime libraries are still loading
    (primops-float calls foreign-call in its body).
  - It needs no compiler: a program whose ccalls are all rts: works
    under petite.
  - rts:L wins over a C function L. When a package's C library has
    its own rintDouble, ours is still used.
  - The rep list is checked when foreign-call is called, as for C.
    The arg values go to the entry as they are, unchecked: integers
    for int, word and addr reps (an addr is an address, read with
    foreign-ref), flonums for float and double. An unlifted arg is
    the Scheme object itself (a thread, a Weak#): that is why
    ThreadId# and Weak# entries need this. The entry returns one
    value: an integer in range for the result rep (nothing checks
    it), or (void) for a void result.
  - If rts:L is not a procedure that takes as many args as the ccall
    has, the first call raises a Chez error. A link failure, like
    "unresolved foreign symbol".

  Rule: an rts: export is named after an RTS or cbits label, never
  after a libc function. The runtime's own libc calls (poll, sinh,
  ...) go through foreign-call too, and an rts:poll would steal them.
  rt-ffi.ss checks this.
  |#

  ;; (environment '(vhc runtime)), made at the first lookup. #f
  ;; before it, and if (vhc runtime) could not be loaded.
  (define rts-env #f)

  ;; Has the first lookup run?
  (define rts-env-tried? #f)

  ;; The value of rts:name in (vhc runtime), or #f if it has none or
  ;; can't be loaded. The guard catches any error of the load: then C
  ;; is the only target, as it was before the dispatch existed.
  (define (rts-value name)
    (unless rts-env-tried?
      (set! rts-env-tried? #t)
      ;; A missing library is an assertion violation; a broken one
      ;; may raise an error.
      (set! rts-env (guard (e [(or (assertion-violation? e) (error? e)) #f])
                      (environment '(vhc runtime)))))
    (let ([sym (string->symbol (string-append "rts:" name))])
      (and rts-env
           (top-level-bound? sym rts-env)
           (top-level-value sym rts-env))))

  ;; The rts: entry for label name, called with n args, or #f if
  ;; (vhc runtime) has none or can't be loaded. Raises if there is
  ;; one, but it is not a procedure of n args (Note [RTS dispatch]).
  (define (rts-entry name n)
    (let ([p (rts-value name)])
      (and p
           (begin
             (unless (and (procedure? p) (bitwise-bit-set? (arity-mask p) n))
               (errorf 'foreign-call "rts:~a does not take ~a args" name n))
             p))))

  ;; A procedure that calls label name: one arg per rep of arg-reps
  ;; (zero reps dropped by codegen), the result as res-rep (void: one
  ;; unspecified value). Checks the reps now. At the first call it
  ;; finds the rts: entry (Note [RTS dispatch]) or the C function
  ;; (Note [Foreign calls]).
  (define (foreign-call name arg-reps res-rep)
    (check-name 'foreign-call name)
    (arg-types 'foreign-call arg-reps)
    (check-result-type 'foreign-call res-rep)
    (let ([proc #f])
      ;; The rts: entry or the foreign procedure, found at the first
      ;; call.
      (define (get)
        (or proc
            (let ([p (or (rts-entry name (length arg-reps))
                         (foreign-procedure-for name arg-reps res-rep))])
              (set! proc p)
              p)))
      (let ([n (length arg-reps)])
        (case n
          [(0) (lambda () ((get)))]
          [(1) (lambda (a) ((get) a))]
          [(2) (lambda (a b) ((get) a b))]
          [(3) (lambda (a b c) ((get) a b c))]
          [(4) (lambda (a b c d) ((get) a b c d))]
          [else
           ;; The wrapper checks the count, so the arity is exact.
           (let ([f (lambda args (apply (get) args))])
             (make-arity-wrapper-procedure f (expt 2 n) #f))]))))

  ;;; Label literals

  #| Note [Label literals]

  (foreign-label NAME KIND) is what codegen binds once per label
  literal &NAME of a module, at module load (Note [Label defines] in
  (vhc backend codegen)). KIND is 'data or 'function (Core's isdata,
  isfunction). It checks its args and gives a procedure of no args
  that returns the address. Nothing is looked up yet, so the module
  loads with NAME missing (D116), and a --native library loaded
  after the module still serves NAME (D242 (4)).

  At the first call it looks, in order:
  1. rts:NAME in (vhc runtime) (rts-value), a pinned bytevector, and
     KIND is data: its address. These are the RTS's data entries
     (RtsFlags, enabled_capabilities in (vhc runtime rts));
  2. any other rts:NAME (a procedure, or a data entry asked as a
     function): a Chez error "rts:NAME has no C address". rts:NAME
     wins over C for a ccall (Note [RTS dispatch]), so &NAME must not
     give the address of another C NAME. A Scheme procedure has no C
     address to give (D242 (2));
  3. the C symbol (foreign-entry, after ensure-entry!);
  4. else a Chez error "unresolved foreign symbol NAME", as a ccall.

  A found address is kept. A failure is not kept: the next call looks
  again, so a library loaded later still serves it. Errors are Chez
  errors, not Haskell exceptions: a link failure (D116). A race on the
  first call is harmless: both find the same address.
  |#

  ;; A procedure of no args that gives the address of label name of
  ;; kind ('data or 'function), found at its first call (Note [Label
  ;; literals]). Checks the args now.
  (define (foreign-label name kind)
    (check-name 'foreign-label name)
    (unless (memq kind '(data function))
      (error 'foreign-label "kind is not data or function" kind))
    (let ([addr #f])
      (lambda ()
        (or addr
            (let ([a (label-address name kind)])
              (set! addr a)
              a)))))

  ;; The address of label name of kind, or a Chez error (Note [Label
  ;; literals]).
  (define (label-address name kind)
    (let ([v (rts-value name)])
      (cond
        [(and v (eq? kind 'data) (pinned-bytevector? v))
         (pinned-bytevector-address v)]
        [v (errorf 'foreign-label "rts:~a has no C address" name)]
        [(ensure-entry! name) (foreign-entry name)]
        [else (errorf 'foreign-label "unresolved foreign symbol ~a" name)])))

  ;; The two foreign procedure makers of call-c-finalizer, made at
  ;; its first call: (fptr) -> procedure of 1 or 2 uptr args.
  (define c-finalizer-1 #f)
  (define c-finalizer-2 #f)

  ;; Calls the C finalizer fptr as GHC's runCFinalizers: flag 0 is
  ;; fptr(ptr), else fptr(eptr, ptr). For (vhc runtime weak). The
  ;; makers are built by eval, as in Note [Foreign calls]. The call is
  ;; unsafe, like every M3 call. Each call builds a new foreign
  ;; procedure: fine while finalizers are rare. M4 runs them in bulk:
  ;; cache by fptr then.
  (define (call-c-finalizer fptr ptr flag eptr)
    (unless c-finalizer-1
      (set! c-finalizer-1
            (eval '(lambda (f) (foreign-procedure f (uptr) void)) (scheme-environment)))
      (set! c-finalizer-2
            (eval '(lambda (f) (foreign-procedure f (uptr uptr) void))
                  (scheme-environment))))
    (if (= flag 0)
        ((c-finalizer-1 fptr) ptr)
        ((c-finalizer-2 fptr) eptr ptr)))

  ;;; C strings

  ;; The bytes of the NUL-terminated C string at addr, without the
  ;; NUL, in a new bytevector. It reads until a NUL, with no bound: a
  ;; bad address kills the process.
  (define (c-string->bytevector addr)
    (let* ([n (let find-nul ([i 0])
                (if (= (foreign-ref 'unsigned-8 addr i) 0) i (find-nul (+ i 1))))]
           [bv (make-bytevector n)])
      (let copy ([i 0])
        (when (< i n)
          (bytevector-u8-set! bv i (foreign-ref 'unsigned-8 addr i))
          (copy (+ i 1))))
      bv))

  ;;; RTS primcall entries

  ;; The string in the NUL-terminated UTF-8 bytes at addr. A bad
  ;; byte becomes U+FFFD. Only literals come here.
  (define (c-string->string addr)
    (utf8->string (c-string->bytevector addr)))

  ;; stg_paniczh: raises a &haskell-panic whose message is the C
  ;; string at addr. GHC's barf aborts the process and can't be
  ;; caught. catch# can't catch it either: it lets &haskell-panic
  ;; through. Scheme code can guard it.
  (define (rts:stg_paniczh addr)
    (raise-haskell-panic (c-string->string addr)))

  ;; stg_absentErrorzh: as stg_paniczh, with GHC's text in front
  ;; (rts/Exception.cmm).
  (define (rts:stg_absentErrorzh addr)
    (let ([s (string-append "Oops!  Entered absent arg " (c-string->string addr))])
      (raise-haskell-panic s))))
