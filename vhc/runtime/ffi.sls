;;; String literals, foreign calls and the RTS primcall entries (spec
;;; §8.3, §8.7, docs/runtime.md).
;;;
;;; A Core string literal ("foo"#, an Addr#) is an immobile bytevector
;;; with its bytes and a trailing NUL. Its Addr# is the address of the
;;; data. Literals never die: make-string-literal keeps each one in a
;;; runtime-wide list (Note [Literal registry]).
;;;
;;; A ccall is a procedure from foreign-call. It finds the C function
;;; at its first call, not before (Note [Foreign calls]).
;;;
;;; A primcall of RTS label L is a call of rts:L (rts-symbol in (vhc
;;; backend names)). M2 has the two panic entries.
;;;
;;; The runtime is checked --no-types, so this library can break a
;;; checker-only STYLE rule, and does:
;;; - top-level mutable variables: the literal registry, the foreign
;;;   procedure cache, the libc flag and the C finalizer makers. M12
;;;   needs a lock on them;
;;; - eval, to build a foreign-procedure form (Note [Foreign calls]);
;;; - reps are symbols, not a sum type: codegen writes them as quoted
;;;   data;
;;; - the rts: names are not kebab-case: they are the RTS labels.
(library (vhc runtime ffi)
  (export
    ;; String literals
    make-string-literal string-literal-address
    ;; Foreign calls
    foreign-call foreign-procedure-for call-c-finalizer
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

  At the first call it asks foreign-procedure-for for the C function.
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

  ;; A procedure that calls C function name: one arg per rep of
  ;; arg-reps (zero reps dropped by codegen), the result as res-rep
  ;; (void: one unspecified value). Checks the reps now and looks up
  ;; name at the first call (Note [Foreign calls]).
  (define (foreign-call name arg-reps res-rep)
    (check-name 'foreign-call name)
    (arg-types 'foreign-call arg-reps)
    (check-result-type 'foreign-call res-rep)
    (let ([proc #f])
      ;; The foreign procedure, found at the first call.
      (define (get)
        (or proc
            (let ([p (foreign-procedure-for name arg-reps res-rep)])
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

  ;;; RTS primcall entries

  ;; The string in the NUL-terminated UTF-8 bytes at addr. A bad
  ;; byte becomes U+FFFD. It reads until a NUL, with no bound: only
  ;; literals come here, and a bad address kills the process.
  (define (c-string->string addr)
    (let* ([n (let find-nul ([i 0])
                (if (= (foreign-ref 'unsigned-8 addr i) 0) i (find-nul (+ i 1))))]
           [bv (make-bytevector n)])
      (let copy ([i 0])
        (when (< i n)
          (bytevector-u8-set! bv i (foreign-ref 'unsigned-8 addr i))
          (copy (+ i 1))))
      (utf8->string bv)))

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
