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
;;; A dynamic ccall (foreign import "dynamic") is a procedure from
;;; foreign-call-dynamic. It takes the C function's address first
;;; (Note [Dynamic calls]).
;;;
;;; A label literal (&S) is a procedure from foreign-label. It finds
;;; the address at its first call (Note [Label literals]).
;;;
;;; A ccall to C carries the thread's errno (Note [errno]).
;;;
;;; A primcall of RTS label L is a call of rts:L (rts-symbol in (vhc
;;; backend names)). This library has the two panic entries and the
;;; two errno entries.
;;;
;;; The runtime is checked --no-types, so this library can break a
;;; checker-only STYLE rule, and does:
;;; - top-level mutable variables: the literal registry, the foreign
;;;   procedure caches, the C finalizer procedure caches (two eqv
;;;   tables by fptr, filled through cache!), the dynamic call
;;;   callers (a table by signature, filled through cache!), the libc
;;;   flag, the C finalizer makers, the (vhc runtime) environment of
;;;   the rts: lookup (with its flag), the errno cache, the errno
;;;   address and the two safe-call hooks (set by sched at load), and
;;;   the count of C finalizers running (c-finalizer-running?). The
;;;   caches change in interrupt windows (Note [Foreign calls]). M12
;;;   needs a lock on them, one errno address per OS thread and one
;;;   errno cache per capability;
;;; - guard in rts-value, so a missing (vhc runtime) leaves the C path
;;;   (Note [RTS dispatch]), and in call-c-finalizer, to take its
;;;   count back down on a raise (it raises again);
;;; - eval, to build a foreign-procedure form (Note [Foreign calls]);
;;; - ($primitive 3 foreign-set!) in the eval'd errno wrapper, an
;;;   unsafe op by hand. The wrapper is compiled at run time at the
;;;   caller's optimize level, so the build's safety setting doesn't
;;;   reach it, and the checked version costs about 13 ns per C call.
;;;   The check can't fail (Note [errno]);
;;; - reps and label kinds are symbols, not a sum type: codegen writes
;;;   them as quoted data;
;;; - the rts: names are not kebab-case: they are the RTS labels.
(library (vhc runtime ffi)
  (export
    ;; String literals
    make-string-literal string-literal-address
    ;; Foreign calls
    foreign-call foreign-call-dynamic foreign-procedure-for call-c-finalizer
    set-safe-call-hooks!
    rep->arg-type rep->result-type
    ;; Callbacks
    c-finalizer-running? reset-c-finalizer-count!
    ;; For the tests
    c-finalizer-cache-count foreign-procedure-cache-count dynamic-maker-cache-count
    dynamic-maker-form
    ;; errno
    current-errno set-current-errno!
    ;; Label literals
    foreign-label
    ;; C strings
    c-string->bytevector
    ;; Writes to an fd
    write-fd!
    ;; RTS primcall entries
    rts:stg_paniczh rts:stg_absentErrorzh
    rts:__hscore_get_errno rts:__hscore_set_errno)
  (import (chezscheme) (vhc runtime prims) (vhc runtime exception)
          (only (vhc runtime thread) all-interrupts-on!
                status-blocked-on-foreign-call
                status-blocked-on-foreign-call-interruptible))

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

  The add has no interrupt window. Codegen calls make-string-literal
  only in module bodies, and they all run before main, with one
  thread. If modules are ever loaded at run time, the add needs a
  window (Note [RTS state windows] in (vhc runtime rts)).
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

  (foreign-call NAME ARG-REPS RES-REP SAFETY) is what codegen binds
  once per ccall signature of a module, at module load (Note [Prims]
  in (vhc backend codegen)). SAFETY is 'unsafe, 'safe or
  'interruptible; anything else is an error when foreign-call is
  called. The 3-arg form is 'unsafe, for the runtime's own calls
  (sched's poll, primops-float, primops-addr). It gives a procedure
  that takes one arg per rep.
  Nothing is looked up yet, so a module with an import that this
  process can't resolve (debugBelch, say) still loads (D116).

  At the first call it looks for an rts: entry (Note [RTS dispatch]).
  If there is none, it asks errno-procedure-for for the C function
  (Note [errno]). Both errno-procedure-for and foreign-procedure-for
  (raw, for the runtime's own calls), each with its own cache:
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
  the cache. The caches are equal hashtables, and equal-hash has
  interrupt checks: an insert switched out there can be lost to
  another's resize. So the lookup runs outside any window, and on a
  miss the check and the eval do too (they can raise, and eval is
  slow). Then a window looks again and sets only if the key is still
  missing. It returns the winner, so one signature always gives one
  procedure (Note [RTS state windows] in (vhc runtime rts)). M12
  needs a lock.

  The lazy caches outside the hashtables (libc-loaded?,
  errno-address, a foreign-call's proc, a foreign-label's addr, and
  the libc procedures of primops-bytearray) have no window: a race
  only does the work twice, and both get the same answer.

  The compiler is there in M2 (dev packaging, the REPL), and spec
  §9.1's standalone packaging embeds scheme.boot too (D202), so eval
  works everywhere.

  The safety is part of the cache key: a safe and an unsafe call of
  one C function are two procedures.

  An unsafe call is the plain wrapper of Note [errno]. A safe or
  interruptible call to C (never an rts: entry: it runs as it is)
  adds the two hooks that sched sets at load (Note [Safe calls] in
  (vhc runtime sched)). ffi can't import sched (sched imports ffi),
  so the hooks are variables here, as thunk's blackhole hooks. The
  wrapper calls them through safe-enter! and safe-leave!, so a new
  set-safe-call-hooks! reaches the procedures built before it:

    (lambda (a0 ...)
      (unless (pinned? aK) (raise-unpinned NAME K))   ; per unlifted arg
      (enter STATUS)                ; window open, status 10 or 11
      ERRNO-WRITE
      (let-values ([(r e) (p a0 ...)])
        (set-box! cell e)
        (leave)                     ; status 0, delivery, window shut
        r))

  p is a plain __errno foreign procedure, not __collect_safe: with
  one capability no other OS thread runs Haskell code, so nothing
  needs the collector while C runs. Codegen is the same either way,
  so M12 can switch to __collect_safe at link time (D77, D306). A
  safe call blocks every thread while C runs, as in GHC's
  non-threaded RTS.

  The whole call runs in one window: the thread is never runnable at
  status 10 or 11. A Chez arg error (a value that doesn't fit its
  type) would be raised inside it, with the window open and the
  status left at 10. Codegen's reps make that impossible from
  Haskell code, so it is an internal error, not guarded.

  The pinned rule (GHC's): a byte array (unlifted) passed to a safe
  call must be pinned. A callback from C may run the collector, which
  moves a bytevector that is not pinned. So an unpinned one is a Chez
  error naming the label and the arg, raised before the window. An
  unsafe call takes any bytevector: no collection runs until it
  returns. C must not keep the pointer in either case.

  C calls back into Haskell through a callable of (vhc runtime
  callback), which reads the reps through rep->arg-type and
  rep->result-type (Note [Incall levels] there).
  |#

  ;; The Chez type of an arg of rep r (a symbol), or #f.
  (define (rep->arg-type r)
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
  (define (rep->result-type r)
    (case r
      [(void) 'void]
      [(unlifted) #f]
      [else (rep->arg-type r)]))

  ;; The Chez type of each of reps. Raises on a rep that has none
  ;; (zero, lifted, tuple, sum, ...).
  ;; who names the caller.
  (define (arg-types who reps)
    (unless (list? reps)
      (error who "arg reps are not a list" reps))
    (map (lambda (r)
           (or (and (symbol? r) (rep->arg-type r))
               (error who "bad arg rep" r)))
         reps))

  ;; The Chez type of result rep r. Raises if it has none. who names
  ;; the caller.
  (define (check-result-type who r)
    (or (rep->result-type r)
        (error who "bad result rep" r)))

  ;; Raises unless name is a non-empty string. who names the caller.
  (define (check-name who name)
    (unless (and (string? name) (> (string-length name) 0))
      (error who "not a string, or empty" name)))

  ;; Has (load-shared-object #f) run yet?
  (define libc-loaded? #f)

  ;; Signature (name res . types) -> foreign procedure.
  (define foreign-procedures (make-hashtable equal-hash equal?))

  ;; How many procedures foreign-procedure-for has built. For the
  ;; tests.
  (define (foreign-procedure-cache-count) (hashtable-size foreign-procedures))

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
            (cache! foreign-procedures key
                    (eval `(foreign-procedure ,name ,types ,res)
                          (scheme-environment)))))))

  ;; Puts p in cache under key, unless another thread did first.
  ;; Returns what is there then (Note [Foreign calls]).
  (define (cache! cache key p)
    (disable-interrupts)
    (let ([q (or (hashtable-ref cache key #f)
                 (begin (hashtable-set! cache key p) p))])
      (enable-interrupts)
      q))

  #| Note [errno]

  errno is per Haskell thread, as in GHC (spec §8.7, D115, D230,
  D245). The real errno is only a transport: Chez's allocator may
  change it at any allocation (mmap with MAP_32BIT, then a fallback,
  leaving ENOMEM), so a value read later, by getErrno, would be
  wrong.

  The live value is errno-cell, a box: the per-capability cache. The
  thread record's errno field holds it while the thread is not
  running. M3 never switches threads, so that field stays 0. M4's
  context switch moves the value between the two. A box, not a
  variable: the eval'd wrappers close over it.

  A C call of foreign-call (errno-procedure-for) does:
  1. write the cache to the real errno (foreign-set! at
     errno-address, level 3: see below). Code like unix's readDirStream resets errno,
     calls, then tests it; and a call that doesn't touch errno leaves
     the cache as it was. GHC does the same: the scheduler restores
     saved_errno when a thread runs (rts/Schedule.c);
  2. call through Chez's __errno convention (10.4.0+). It gives two
     values: the result and errno right after the call;
  3. store that errno in the cache, return the result.

  Why nothing can run between the C return and the capture (Chez
  10.4.1): the save-errno C entry (S_save_errno, c/schsig.c) is
  called right after the C call, in the same machine code
  (add-deactivate/errno in s/x86_64.ss). Under __collect_safe too,
  before the thread is activated again. Event checks are placed by
  np-insert-trap-check and np-place-overflow-and-trap
  (s/cpnanopass.ss): at procedure entries, loops and some branches
  that make a call, never inside that sequence. So no Scheme handler
  (the SIGPIPE one, say) runs in between. After that the value is a
  Scheme local.

  The gap before the call is wider. cp0 moves the foreign
  procedure's arg checks after our write. With fixnum args nothing
  runs there; a bignum arg (a word64 >= 2^60) calls a library
  compare, which may have an event check. A safe call writes errno
  inside its window (Note [Foreign calls]), so no event check runs
  in that gap there. Under __collect_safe (M12), deactivate-thread, a C call,
  also runs between the write and the C function, so the write must
  survive it. GHC writes errno right before the call too, with the
  same kind of gap.

  errno-address is __errno_location() (__error() on macOS), fetched
  at the first build. It is per OS thread: fine for M3's one OS
  thread. M12 and callbacks from foreign OS threads need one per OS
  thread, and a cache per capability.

  Which calls carry errno: the Haskell ones. That is foreign-call's
  C path and foreign-call-dynamic: every codegen ccall, the capi
  stubs, primops-float's libm calls, primops-addr's memmove and
  memset, sched's poll (it runs with no thread current, so the cache
  is scratch there). The runtime's own work leaves the cache alone,
  as GHC's RTS runs with errno saved in the TSO:
  - foreign-procedure-for is raw (one value, no cache). rts.sls and
    primops-bytearray use it. They may change the real errno: that
    no longer matters, as the next Haskell call writes it first.
    primops-bytearray's memmove, memset and memcmp stay raw: they
    never set errno, so it makes no difference;
  - call-c-finalizer is raw (GHC runs C finalizers in the RTS);
  - an rts: entry makes no C call and leaves the cache alone, except
    the two errno entries. Rule: an rts: entry that models a C
    function documented to set errno sets the cache. Today none does;
  - foreign-label makes no call.

  __hscore_get_errno and __hscore_set_errno (base's getErrno and
  setErrno, INLINE C in GHC's HsBase.h) are rts: entries on the
  cache.

  The write is ($primitive 3 foreign-set!), with no checks. The
  wrapper is eval'd at run time at the caller's optimize level, not
  the build's, so "safety is a build setting" doesn't reach it. Below
  level 3 foreign-set! is a checked library call: about 13 ns per C
  call. The check can't fail: the address is the fetched errno
  address, and the value is an int32 from the cache, which only the
  int32 set entry and C's errno write.

  Cost: about 3 ns per call on the sandbox (spikes/s05-errno). S11
  measures again under M4.

  M4: an interrupt handler that runs Haskell code (a signal handler
  thread, a finalizer) must run on its own thread's errno, or save
  and restore the cache. Else it can change the cache between a
  ccall and getErrno, or between our write and the C call (above).
  In M3 none does: SIGPIPE's handler is a no-op. Under
  __collect_safe, deactivate-thread must leave the real errno alone.
  |#

  ;; The errno cache (Note [errno]). Starts at 0, as GHC's
  ;; saved_errno.
  (define errno-cell (box 0))

  ;; The running thread's errno.
  (define (current-errno) (unbox errno-cell))

  ;; Sets the running thread's errno to e, an int.
  (define (set-current-errno! e) (set-box! errno-cell e))

  ;; The address of the real errno, or #f before the first build.
  (define errno-address #f)

  ;; The address of the real errno: __errno_location(), or __error()
  ;; on macOS. Fetched once (Note [errno]).
  (define (get-errno-address)
    (or errno-address
        (let* ([name (cond
                       [(ensure-entry! "__errno_location") "__errno_location"]
                       [(ensure-entry! "__error") "__error"]
                       [else (error 'foreign-call
                                    "no __errno_location or __error in this process")])]
               [a ((foreign-procedure-for name '() 'addr))])
          (set! errno-address a)
          a)))

  ;; Signature (name status res . types) -> procedure that carries
  ;; errno.
  (define errno-procedures (make-hashtable equal-hash equal?))

  ;; As foreign-procedure-for, but the procedure carries the cached
  ;; errno across the call (Note [errno]). It returns one value.
  ;; status: #f for an unsafe call, else the status of the safe call
  ;; (10 or 11), with the hooks and the pinned check around it (Note
  ;; [Foreign calls]).
  (define (errno-procedure-for name arg-reps res-rep status)
    (check-name 'foreign-call name)
    (let* ([types (arg-types 'foreign-call arg-reps)]
           [res (check-result-type 'foreign-call res-rep)]
           [key (cons name (cons status (cons res types)))])
      (or (hashtable-ref errno-procedures key #f)
          (begin
            (unless (ensure-entry! name)
              (errorf 'foreign-call "unresolved foreign symbol ~a" name))
            (let* ([args (arg-names types)]
                   [maker (eval `(lambda (cell addr enter leave pinned? raise-unpinned)
                                   (let ([p (foreign-procedure __errno ,name ,types
                                                               ,res)])
                                     (lambda ,args
                                       ,@(errno-call-body name arg-reps args status))))
                                (scheme-environment))]
                   [p (maker errno-cell (get-errno-address) safe-enter! safe-leave!
                             pinned-bytevector? raise-unpinned)])
              (cache! errno-procedures key p))))))

  ;; The names a0 a1 … of a wrapper's args, one per type.
  (define (arg-names types)
    (map (lambda (i) (string->symbol (format "a~a" i)))
         (iota (length types))))

  ;; The body of an eval'd wrapper that calls p, an __errno foreign
  ;; procedure, on args (Note [errno]). status as errno-procedure-for:
  ;; a safe call adds the pinned checks and the hooks (Note [Foreign
  ;; calls]). The body's free names are p, the args and the maker's
  ;; params: cell addr enter leave pinned? raise-unpinned. name is for
  ;; the pinned error.
  (define (errno-call-body name arg-reps args status)
    (let ([call `(let-values ([(r e) (p ,@args)])
                   (set-box! cell e)
                   ,@(if status '((leave)) '())
                   r)]
          [write-errno '(($primitive 3 foreign-set!) 'int addr 0 (unbox cell))])
      (if status
          `(,@(pinned-checks name arg-reps args)
            (enter ,status)
            ,write-errno
            ,call)
          `(,write-errno ,call))))

  ;; The pinned checks of a safe call: one per unlifted arg (Note
  ;; [Foreign calls]). args are the wrapper's arg names.
  (define (pinned-checks name arg-reps args)
    (let loop ([reps arg-reps] [args args] [k 0] [acc '()])
      (cond
        [(null? reps) (reverse acc)]
        [(eq? (car reps) 'unlifted)
         (loop (cdr reps) (cdr args) (+ k 1)
               (cons `(unless (pinned? ,(car args)) (raise-unpinned ,name ,k))
                     acc))]
        [else (loop (cdr reps) (cdr args) (+ k 1) acc)])))

  ;; The error of an unpinned byte array as arg k (from 0) of a safe
  ;; call of name. The who of every error here is 'foreign-call, the
  ;; public name, as the other checks of this library.
  (define (raise-unpinned name k)
    (errorf 'foreign-call "~a: arg ~a of a safe call is not a pinned byte array"
            name k))

  ;;; The safe-call hooks (Note [Foreign calls])

  ;; (enter-hook status) opens the call's window and marks the
  ;; current thread. (leave-hook) undoes it, delivers what is pending
  ;; and shuts the window. sched sets them at load. Until then, a
  ;; Chez error.
  (define (enter-hook status)
    (all-interrupts-on!)
    (error 'foreign-call "no scheduler"))

  (define (leave-hook)
    (all-interrupts-on!)
    (error 'foreign-call "no scheduler"))

  ;; For sched, at load. The tests wrap them too.
  (define (set-safe-call-hooks! enter leave)
    (set! enter-hook enter)
    (set! leave-hook leave))

  ;; What the wrappers call: the hooks as they are now.
  (define (safe-enter! status) (enter-hook status))
  (define (safe-leave!) (leave-hook))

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
  ;; rts-env is set before the flag: environment has interrupt checks,
  ;; and a thread switched in there must not see the flag with no env
  ;; (it would go to C, and keep C for good). A race only makes the
  ;; env twice.
  (define (rts-value name)
    (unless rts-env-tried?
      ;; A missing library is an assertion violation; a broken one
      ;; may raise an error.
      (let ([env (guard (e [(or (assertion-violation? e) (error? e)) #f])
                   (environment '(vhc runtime)))])
        (set! rts-env env)
        (set! rts-env-tried? #t)))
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
  ;; unspecified value). safety: 'unsafe (the default), 'safe or
  ;; 'interruptible. Checks the reps and the safety now. At the first
  ;; call it finds the rts: entry (Note [RTS dispatch]) or the C
  ;; function (Note [Foreign calls]).
  (define foreign-call
    (case-lambda
      [(name arg-reps res-rep) (build-foreign-call name arg-reps res-rep 'unsafe)]
      [(name arg-reps res-rep safety) (build-foreign-call name arg-reps res-rep safety)]))

  ;; The status a C call of safety runs at: #f for unsafe.
  (define (safety-status safety)
    (case safety
      [(unsafe) #f]
      [(safe) status-blocked-on-foreign-call]
      [(interruptible) status-blocked-on-foreign-call-interruptible]
      [else (error 'foreign-call "not unsafe, safe or interruptible" safety)]))

  ;; foreign-call with the safety given.
  (define (build-foreign-call name arg-reps res-rep safety)
    (check-name 'foreign-call name)
    (arg-types 'foreign-call arg-reps)
    (check-result-type 'foreign-call res-rep)
    (let ([status (safety-status safety)] [proc #f])
      ;; The rts: entry or the foreign procedure, found at the first
      ;; call.
      (define (get)
        (or proc
            (let ([p (or (rts-entry name (length arg-reps))
                         (errno-procedure-for name arg-reps res-rep status))])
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

  ;;; Dynamic calls

  #| Note [Dynamic calls]

  (foreign-call-dynamic ARG-REPS RES-REP SAFETY) is what codegen binds
  once per dynamic ccall signature of a module (Note [Prims] in (vhc
  backend codegen)). ARG-REPS are the reps of the args after the
  address. It checks the reps and the safety at once, as
  foreign-call, and gives a procedure of n+1 args: the C function's
  address (an integer, the FunPtr's Addr#), then one arg per rep.

  At its first call it gets the signature's caller from
  dynamic-callers, a table by (status res . types), filled through
  cache! (Note [Foreign calls]). On a miss, dynamic-maker-form gives
  the maker, which is eval'd once per signature:

    (lambda (cell addr enter leave pinned? raise-unpinned)
      (lambda (fptr a0 ...)
        (let ([p (foreign-procedure __errno fptr (TYPE ...) RES)])
          PINNED-CHECKS (enter STATUS) ERRNO-WRITE CALL)))

  The maker is applied to the errno cell and address, the two hooks
  and the pinned check, as errno-procedure-for's. What it gives is the
  caller, the inner lambda. The let's body is the one of a static
  call (errno-call-body): errno, the pinned checks and the hooks work
  the same. An unsafe call has no checks and no hooks.

  - p is made at each call, from the address. It allocates (about 48
    bytes), and an allocation can change the real errno (Note
    [errno]). So p is made first, before the errno write. rt-ffi.ss
    checks the form's shape.
  - There is no cache by address: spike S11 measured the call with p
    made each time against one cached by address, and found no
    difference (-2.2 / +0.1 ns, noise).
  - There is no rts: dispatch: the address is a C function's.
  - A NULL address, or one that is not a C function of that
    signature, is undefined, as in GHC (it may crash the process).
  |#

  ;; Signature (status res . types) -> caller (fptr a0 ...) (Note
  ;; [Dynamic calls]).
  (define dynamic-callers (make-hashtable equal-hash equal?))

  ;; How many dynamic call makers are built: one per caller in the
  ;; table. For the tests.
  (define (dynamic-maker-cache-count) (hashtable-size dynamic-callers))

  ;; The maker datum of a dynamic call of arg-reps (Chez types types)
  ;; with Chez result type res, at status (#f: unsafe). See Note
  ;; [Dynamic calls].
  (define (maker-form arg-reps types res status)
    (let ([args (arg-names types)])
      `(lambda (cell addr enter leave pinned? raise-unpinned)
         (lambda (fptr ,@args)
           (let ([p (foreign-procedure __errno fptr ,types ,res)])
             ,@(errno-call-body "dynamic" arg-reps args status))))))

  ;; The maker datum for foreign-call-dynamic's args, checked as it
  ;; checks them. For the tests.
  (define (dynamic-maker-form arg-reps res-rep safety)
    (maker-form arg-reps
                (arg-types 'foreign-call-dynamic arg-reps)
                (check-result-type 'foreign-call-dynamic res-rep)
                (safety-status safety)))

  ;; The caller of a dynamic call of arg-reps (Chez types types) with
  ;; Chez result type res, at status (#f: unsafe). Its maker is
  ;; eval'd once per signature.
  (define (dynamic-caller arg-reps types res status)
    (let ([key (cons status (cons res types))])
      (or (hashtable-ref dynamic-callers key #f)
          (let* ([maker (eval (maker-form arg-reps types res status)
                              (scheme-environment))]
                 [p (maker errno-cell (get-errno-address) safe-enter! safe-leave!
                           pinned-bytevector? raise-unpinned)])
            (cache! dynamic-callers key p)))))

  ;; A procedure that calls the C function at its first arg, an
  ;; address, with one more arg per rep of arg-reps, the result as
  ;; res-rep. safety: 'unsafe, 'safe or 'interruptible. Checks the
  ;; reps and the safety now (Note [Dynamic calls]).
  (define (foreign-call-dynamic arg-reps res-rep safety)
    (let ([types (arg-types 'foreign-call-dynamic arg-reps)]
          [res (check-result-type 'foreign-call-dynamic res-rep)]
          [status (safety-status safety)]
          [proc #f])
      ;; The caller, found at the first call.
      (define (get)
        (or proc
            (let ([p (dynamic-caller arg-reps types res status)])
              (set! proc p)
              p)))
      (let ([n (length arg-reps)])
        (case n
          [(0) (lambda (f) ((get) f))]
          [(1) (lambda (f a) ((get) f a))]
          [(2) (lambda (f a b) ((get) f a b))]
          [(3) (lambda (f a b c) ((get) f a b c))]
          [(4) (lambda (f a b c d) ((get) f a b c d))]
          [else
           ;; The wrapper checks the count, so the arity is exact.
           (let ([g (lambda args (apply (get) args))])
             (make-arity-wrapper-procedure g (expt 2 (+ n 1)) #f))]))))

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

  ;; The procedures call-c-finalizer made, by fptr: one table for
  ;; fptr(ptr), one for fptr(eptr, ptr).
  (define c-finalizer-procs-1 (make-eqv-hashtable))
  (define c-finalizer-procs-2 (make-eqv-hashtable))

  ;; How many procedures are cached. For the tests.
  (define (c-finalizer-cache-count)
    (+ (hashtable-size c-finalizer-procs-1) (hashtable-size c-finalizer-procs-2)))

  ;; How many call-c-finalizer calls are in C now. A callback reads
  ;; it (c-finalizer-running?): GHC's running_finalizers, which
  ;; rts_lock checks. It is only changed inside call-c-finalizer's
  ;; window, and a raise from the C call takes it back down.
  (define c-finalizers-running 0)

  ;; Is a C finalizer running (in C) now? A callback that sees #t
  ;; gives GHC's "a C finalizer called back into Haskell" error.
  (define (c-finalizer-running?) (> c-finalizers-running 0))

  ;; Sets the count to 0. For the tool reset (sched's
  ;; reset-scheduler!): a Haskell raise out of a C finalizer can jump
  ;; past call-c-finalizer's guard (a catch# landing is a
  ;; continuation).
  (define (reset-c-finalizer-count!) (set! c-finalizers-running 0))

  ;; The procedure for fptr in table, made by maker on a miss. The
  ;; lookup and the make are outside any window, the insert is in
  ;; one (cache!, Note [Foreign calls]).
  (define (c-finalizer-proc table maker fptr)
    (or (hashtable-ref table fptr #f)
        (cache! table fptr (maker fptr))))

  ;; Calls the C finalizer fptr as GHC's runCFinalizers: flag 0 is
  ;; fptr(ptr), else fptr(eptr, ptr). For (vhc runtime weak). The
  ;; makers are built by eval, as in Note [Foreign calls]. The call is
  ;; unsafe, like every M3 call. The procedure is cached by fptr: a
  ;; finalizer batch calls the same function many times. Both makers
  ;; are built before either set!, and the test is on the second:
  ;; eval has interrupt checks, so another thread can call in
  ;; between. The C call itself runs with interrupts off: the timer
  ;; must not switch threads inside a callback (Note [C finalizers
  ;; run atomically] in (vhc runtime weak), D289). The call is counted
  ;; in c-finalizers-running. A raise from it takes the count back
  ;; down (the guard) and goes on; the disable count stays up, for
  ;; the catch site to fix.
  (define (call-c-finalizer fptr ptr flag eptr)
    (unless c-finalizer-2
      (let ([m1 (eval '(lambda (f) (foreign-procedure f (uptr) void))
                      (scheme-environment))]
            [m2 (eval '(lambda (f) (foreign-procedure f (uptr uptr) void))
                      (scheme-environment))])
        (set! c-finalizer-1 m1)
        (set! c-finalizer-2 m2)))
    (let ([f (if (= flag 0)
                 (c-finalizer-proc c-finalizer-procs-1 c-finalizer-1 fptr)
                 (c-finalizer-proc c-finalizer-procs-2 c-finalizer-2 fptr))])
      (disable-interrupts)
      (set! c-finalizers-running (+ c-finalizers-running 1))
      (guard (e [else
                 (set! c-finalizers-running (- c-finalizers-running 1))
                 (raise e)])
        (if (= flag 0) (f ptr) (f eptr ptr)))
      (set! c-finalizers-running (- c-finalizers-running 1))
      (enable-interrupts)))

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

  ;;; Writes to an fd

  ;; Writes all of bv to fd with write(2): no buffer, as GHC's
  ;; errorBelch and debugBelch. A short write: write the rest. An
  ;; error (say the fd is closed): stop, quietly.
  (define (write-fd! fd bv)
    (let ([c-write (foreign-procedure-for "write" '(int32 unlifted word64) 'int64)])
      (let loop ([bv bv])
        (let ([n (c-write fd bv (bytevector-length bv))])
          (when (and (> n 0) (< n (bytevector-length bv)))
            (let ([rest (make-bytevector (- (bytevector-length bv) n))])
              (bytevector-copy! bv n rest 0 (bytevector-length rest))
              (loop rest)))))))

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
      (raise-haskell-panic s)))

  ;; __hscore_get_errno: the running thread's errno, an Int32#
  ;; (Note [errno]).
  (define (rts:__hscore_get_errno) (unbox errno-cell))

  ;; __hscore_set_errno: sets the running thread's errno to e. Void.
  (define (rts:__hscore_set_errno e) (set-box! errno-cell e)))
