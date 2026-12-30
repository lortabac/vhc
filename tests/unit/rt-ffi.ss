;;; Tests for foreign calls, the rts: dispatch, errno, safe calls,
;;; dynamic calls, label literals, the RTS panic entries and primops-misc
;;; (docs/runtime.md). An rt- test: it runs against both variants.
;;;
;;; Only libc functions with good args are called. Every address is
;;; a string literal (the registry keeps it alive) or NULL where C
;;; allows it.
(import (chezscheme) (tests harness)
        (only (tests unit-util) contains? run-capture scheme-bin)
        (only (tests rt-util) vals)
        (vhc runtime exception)
        (vhc runtime thunk)
        (vhc runtime data)
        (vhc runtime ffi)
        (vhc runtime primops-misc)
        (only (vhc runtime sched) prim:delay^ prim:waitRead^ prim:waitWrite^
              safe-call-enter! safe-call-leave!)
        (only (vhc runtime thread) current-thread new-thread! thread-id
              thread-status thread-blocked-on status-running
              status-blocked-on-foreign-call
              status-blocked-on-foreign-call-interruptible)
        (only (vhc runtime rts) rts:RtsFlags)
        (only (vhc runtime platform) sigpipe)
        (only (vhc runtime prims) pinned-bytevector-address make-pinned-bytevector))

(define (sort-symbols xs)
  (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b)))
             xs))

;; The Addr# of a new literal with the bytes of string s (UTF-8).
(define (literal-address s)
  (string-literal-address (make-string-literal (string->utf8 s))))

;; The condition that thunk raises, or #f if it returns.
(define (raised thunk)
  (call/cc
   (lambda (k)
     (with-exception-handler
      (lambda (c) (k c))
      (lambda () (thunk) #f)))))

;; The text display-condition prints for c.
(define (condition-text c)
  (call-with-string-output-port (lambda (p) (display-condition c p))))

;;; Exports

(check-equal! "ffi exports"
              (sort-symbols
               '(make-string-literal string-literal-address foreign-call
                 foreign-call-dynamic dynamic-maker-cache-count dynamic-maker-form
                 foreign-procedure-for call-c-finalizer set-safe-call-hooks!
                 rep->arg-type rep->result-type
                 c-finalizer-running? reset-c-finalizer-count!
                 c-finalizer-cache-count
                 foreign-procedure-cache-count
                 foreign-label c-string->bytevector
                 write-fd! current-errno set-current-errno!
                 rts:stg_paniczh rts:stg_absentErrorzh
                 rts:__hscore_get_errno rts:__hscore_set_errno))
              (sort-symbols (environment-symbols (environment '(vhc runtime ffi)))))

(check-equal! "primops-misc exports"
              (sort-symbols
               '(prim:raiseDivZero^ prim:raiseOverflow^ prim:raiseUnderflow^
                 prim:reallyUnsafePtrEquality^ prim:dataToTagSmall^
                 prim:dataToTagLarge^
                 prim:getCCSOf^ prim:getCurrentCCS^ prim:clearCCS^
                 prim:traceEvent^ prim:traceMarker^ prim:traceBinaryEvent^
                 prim:whereFrom^ prim:annotateStack^
                 prim:prefetchByteArray0^ prim:prefetchByteArray1^
                 prim:prefetchByteArray2^ prim:prefetchByteArray3^
                 prim:prefetchMutableByteArray0^ prim:prefetchMutableByteArray1^
                 prim:prefetchMutableByteArray2^ prim:prefetchMutableByteArray3^
                 prim:prefetchAddr0^ prim:prefetchAddr1^
                 prim:prefetchAddr2^ prim:prefetchAddr3^
                 prim:prefetchValue0^ prim:prefetchValue1^
                 prim:prefetchValue2^ prim:prefetchValue3^
                 rts:reallyUnsafePtrEqualityUpToTag))
              (sort-symbols
               (environment-symbols (environment '(vhc runtime primops-misc)))))

;;; Calls into libc

(define strlen (foreign-call "strlen" '(addr) 'int))

(check-equal! "strlen of a literal" 5 (strlen (literal-address "hello")))
(check-equal! "strlen of an empty literal" 0 (strlen (literal-address "")))
(check-equal! "strlen of a bytevector (unlifted)" 2
              ((foreign-call "strlen" '(unlifted) 'int) (bytevector 104 105 0)))
(check-equal! "strlen as int64" 3
              ((foreign-call "strlen" '(addr) 'int64) (literal-address "abc")))
(check-equal! "abs, int32" 5 ((foreign-call "abs" '(int32) 'int32) -5))
(check-equal! "labs, int" (- (expt 2 63) 1)
              ((foreign-call "labs" '(int) 'int) (- 1 (expt 2 63))))
(check-equal! "atof, double" 1.5
              ((foreign-call "atof" '(addr) 'double) (literal-address "1.5")))

;; strtoul with a NULL end pointer, which C allows.
(check-equal! "strtoul, word" (- (expt 2 64) 1)
              ((foreign-call "strtoul" '(addr addr int32) 'word)
               (literal-address "18446744073709551615") 0 10))

;; A void result is one value.
(check-equal! "void result: one value" 1
              (length (call-with-values
                       (lambda () ((foreign-call "srand" '(word32) 'void) 1))
                       list)))

;;; The rts: dispatch (Note [RTS dispatch])

(check-equal! "rts: rtsSupportsBoundThreads gives 0" 0
              ((foreign-call "rtsSupportsBoundThreads" '() 'int)))
;; Load libc so foreign-entry? sees C symbols.
(load-shared-object #f)
;; Not a C symbol: the C path would have raised.
(check! "rts: rtsSupportsBoundThreads is not in C"
        (not (foreign-entry? "rtsSupportsBoundThreads")))
(check-equal! "rts: an unlifted arg is the object (rts_getThreadId)"
              (thread-id (current-thread))
              ((foreign-call "rts_getThreadId" '(unlifted) 'word64) (current-thread)))
(check-equal! "rts: eq_thread" 1
              ((foreign-call "eq_thread" '(unlifted unlifted) 'int32)
               (current-thread) (current-thread)))
(check-equal! "rts: eq_thread, another thread" 0
              ((foreign-call "eq_thread" '(unlifted unlifted) 'int32)
               (current-thread) (new-thread!)))
(check-equal! "rts: rintDouble" 2.0 ((foreign-call "rintDouble" '(double) 'double) 2.5))
(check-equal! "rts: a void result is one value" 1
              (length (vals (lambda () ((foreign-call "performGC" '() 'void))))))

;; A wrong arg count: a Chez error at the first call, naming rts:L.
(define bad-count (foreign-call "rts_getThreadId" '() 'word64))

(check! "rts: a wrong count still makes the procedure" (procedure? bad-count))
(let ([c (raised bad-count)])
  (check! "rts: a wrong count raises" (condition? c))
  (check! "rts: not a haskell exception" (not (haskell-exception? c)))
  (check-equal! "rts: a wrong count, message" "rts:rts_getThreadId does not take 0 args"
                (apply format (condition-message c) (condition-irritants c))))
(check! "rts: a wrong count raises again" (condition? (raised bad-count)))

;; A libc name has no rts: entry: it still goes to C.
(check-equal! "rts: strlen still goes to C" 2
              ((foreign-call "strlen" '(unlifted) 'int) (bytevector 104 105 0)))

;; The rule of Note [RTS dispatch]: no rts: export of (vhc runtime) is
;; named after a C symbol of the process (libc and friends), or it
;; would steal the runtime's own calls to it. libc is loaded above.
;; library-exports needs the library loaded: load it here, not only
;; through the dispatch above.
(environment '(vhc runtime))
(check-equal! "rts: no entry is named after a C symbol" '()
              (filter
               (lambda (sym)
                 (let ([s (symbol->string sym)])
                   (and (> (string-length s) 4)
                        (string=? (substring s 0 4) "rts:")
                        (foreign-entry? (substring s 4 (string-length s))))))
               (library-exports '(vhc runtime))))

;; Without (vhc runtime), every call goes to C: libc works, an rts:
;; name is an unresolved symbol. A child process gets only the
;; runtime's own libraries (a link to the variant's objects), not the
;; umbrella.
(let* ([portable? (equal? (getenv "VHC_RTS_VARIANT") "portable")]
       [obj (if portable? "build/portable/obj" "build/obj")]
       [gen (if portable? "build/portable/gen" "build/gen")]
       [dir "build/test-rts-no-umbrella"]
       [script (string-append dir "/t.ss")])
  (system (string-append "rm -rf " dir " && mkdir -p " dir "/vhc && ln -s "
                         (current-directory) "/" obj "/vhc/runtime " dir "/vhc/runtime"))
  (with-output-to-file script
    (lambda ()
      (write '(import (chezscheme) (vhc runtime ffi)))
      (write '(define (message thunk)
                (guard (c [#t (apply format (condition-message c)
                                     (condition-irritants c))])
                  (thunk))))
      (write '(printf "~a|~a|~a|~a"
                      ((foreign-call "strlen" '(unlifted) 'int) (bytevector 104 105 0))
                      (message (lambda ()
                                 ((foreign-call "rtsSupportsBoundThreads" '() 'int))))
                      (= ((foreign-label "free" 'function)) (foreign-entry "free"))
                      (message (foreign-label "RtsFlags" 'data)))))
    'replace)
  (let-values ([(status out err)
                (run-capture (string-append (scheme-bin) " --libdirs '" dir ":" gen
                                            "' --libexts .sls --script " script))])
    (check-equal! "rts: no umbrella: libc works, rts: names are C's"
                  (list 0 (string-append
                           "2|unresolved foreign symbol rtsSupportsBoundThreads"
                           "|#t|unresolved foreign symbol RtsFlags"))
                  (list status out))))

;;; errno (Note [errno] in ffi.sls)

;; base's getErrno and setErrno, as base calls them.
(define get-errno (foreign-call "__hscore_get_errno" '() 'int32))
(define set-errno (foreign-call "__hscore_set_errno" '(int32) 'void))

;; Writes v to the real errno, behind the cache's back.
(define (real-errno-set! v)
  (foreign-set! 'int ((foreign-procedure-for "__errno_location" '() 'addr)) 0 v))

;; The errno that a direct __errno call of read(-1) gives: EBADF.
(define ebadf
  (let ([p (eval '(foreign-procedure __errno "read" (int uptr size_t) ssize_t)
                 (scheme-environment))])
    (let-values ([(r e) (p -1 0 0)]) e)))

;; As Chez's allocator may: leave ENOMEM (12) in the real errno, then
;; allocate a lot and collect.
(define (clobber-errno!)
  (real-errno-set! 12)
  (let loop ([i 0])
    (when (< i 1000)
      (make-bytevector 100000)
      (loop (+ i 1))))
  (collect (collect-maximum-generation)))

(define c-read (foreign-call "read" '(int32 addr word64) 'int64))
(define c-getpid (foreign-call "getpid" '() 'int32))

(check! "errno: EBADF probe" (> ebadf 0))
(check-equal! "errno: a failed read gives -1" -1 (c-read -1 0 0))
(clobber-errno!)
(check-equal! "errno: getErrno after a failed read and allocation" ebadf (get-errno))
(check-equal! "errno: current-errno is the cache" ebadf (current-errno))

(for-each
 (lambda (v)
   (set-errno v)
   (check-equal! (format "errno: set then get ~a" v) v (get-errno)))
 '(7 0 -1))
(set-current-errno! 3)
(check-equal! "errno: set-current-errno!" 3 (get-errno))
(check-equal! "errno: a void entry gives one value" 1
              (length (vals (lambda () (set-errno 0)))))

;; D115's bug: a stale real errno must not show up after a call
;; that doesn't set it.
(set-errno 0)
(real-errno-set! 12)
(c-getpid)
(check-equal! "errno: a call that doesn't set it keeps the cache" 0 (get-errno))

;; The cache goes to the real errno before the call.
(set-errno 12345)
(c-getpid)
(check-equal! "errno: kept across getpid" 12345 (get-errno))
(let ([buf (make-bytevector 64 0)])
  (set-errno 12345)
  ((foreign-call "snprintf" '(unlifted word addr) 'int32) buf 64 (literal-address "%m"))
  (let* ([n (let loop ([i 0]) (if (= (bytevector-u8-ref buf i) 0) i (loop (+ i 1))))]
         [s (utf8->string (bytevector-truncate! buf n))])
    ;; glibc only: %m is strerror(errno).
    (when (and (>= (string-length s) 13) (string=? (substring s 0 13) "Unknown error"))
      (check-equal! "errno: C sees the cache (snprintf %m)" "Unknown error 12345" s))))

;; rts: entries and the raw path leave the cache alone.
(set-errno 42)
((foreign-call "getMonotonicNSec" '() 'word64))
(check-equal! "errno: an rts: entry keeps the cache" 42 (get-errno))
(set-errno 5)
(check-equal! "errno: a raw read fails" -1
              ((foreign-procedure-for "read" '(int32 addr word64) 'int64) -1 0 0))
(check-equal! "errno: foreign-procedure-for keeps the cache" 5 (get-errno))

;; The arity 5 path: select with a zero timeout succeeds.
(set-errno 9)
((foreign-call "select" '(int32 addr addr addr unlifted) 'int32)
 0 0 0 0 (make-bytevector 16 0))
(check-equal! "errno: kept across select (5 args)" 9 (get-errno))

;; EPIPE with a SIGPIPE handler on: the signal is queued, and the
;; handler runs at a later event check, after the capture. A test
;; handler sets a flag, so we see it ran.
(let* ([c-pipe (foreign-call "pipe" '(unlifted) 'int32)]
       [c-write (foreign-call "write" '(int32 unlifted word64) 'int64)]
       [c-close (foreign-call "close" '(int32) 'int32)]
       [raw-write (eval '(foreign-procedure __errno "write" (int u8* size_t) ssize_t)
                        (scheme-environment))]
       [fds '()]
       [ran? #f]
       ;; A new pipe with its read end closed. Returns the write end.
       [broken (lambda ()
                 (let ([bv (make-bytevector 8 0)])
                   (unless (= (c-pipe bv) 0)
                     (error 'rt-ffi "pipe failed"))
                   (c-close (bytevector-s32-native-ref bv 0))
                   (set! fds (cons (bytevector-s32-native-ref bv 4) fds))
                   (car fds)))])
  (dynamic-wind
   (lambda () (register-signal-handler sigpipe (lambda (sig) (set! ran? #t))))
   (lambda ()
     (let* ([w1 (broken)]
            [w2 (broken)]
            [epipe (let-values ([(r e) (raw-write w1 (bytevector 1) 1)]) e)])
       ;; Let the probe's handler run first.
       (clobber-errno!)
       (set! ran? #f)
       (set-errno 0)
       (check-equal! "errno: write to a broken pipe fails" -1
                     (c-write w2 (bytevector 1) 1))
       (check-equal! "errno: EPIPE" epipe (get-errno))
       (clobber-errno!)
       (check! "errno: the SIGPIPE handler ran" ran?)
       (check-equal! "errno: EPIPE after the handler ran" epipe (get-errno))))
   (lambda ()
     (for-each c-close fds)
     ;; Back to Chez's start: SIGPIPE ignored (SIG_IGN is 1).
     ((foreign-procedure-for "signal" '(int32 addr) 'addr) sigpipe 1))))

;; Both entries are in the umbrella, so the dispatch finds them.
(check-equal! "errno: the umbrella has the entries"
              '(rts:__hscore_get_errno rts:__hscore_set_errno)
              (filter (lambda (s) (memq s '(rts:__hscore_get_errno rts:__hscore_set_errno)))
                      (sort-symbols (library-exports '(vhc runtime)))))

;; Leave a clean state for later tests and files.
(set-errno 0)
(real-errno-set! 0)

;;; Safe calls (Note [Foreign calls], Note [Safe calls] in sched.sls)

;; The disable count now.
(define (count-now)
  (let ([n (disable-interrupts)])
    (enable-interrupts)
    (- n 1)))

;; The message of condition c, with its irritants.
(define (formatted c) (apply format (condition-message c) (condition-irritants c)))

;; Are interrupts on, and is the current thread back at status 0?
(define (after-call-ok?)
  (and (= 0 (count-now))
       (= status-running (thread-status (current-thread)))
       (not (thread-blocked-on (current-thread)))))

(define getpid (foreign-call "getpid" '() 'int32))
(define safe-getpid (foreign-call "getpid" '() 'int32 'safe))

(check-equal! "safe: getpid" (getpid) (safe-getpid))
(check! "safe: getpid, after" (after-call-ok?))
(check-equal! "safe: sleep(0)" 0 ((foreign-call "sleep" '(word32) 'word32 'safe) 0))
(check-equal! "interruptible: getpid" (getpid)
              ((foreign-call "getpid" '() 'int32 'interruptible)))
(check! "interruptible: getpid, after" (after-call-ok?))
(check-equal! "unsafe, 4 args: abs" 5 ((foreign-call "abs" '(int32) 'int32 'unsafe) -5))
(let ([c (raised (lambda () (foreign-call "abs" '(int32) 'int32 'sometimes)))])
  (check! "a bad safety raises at load" (condition? c))
  (check-equal! "a bad safety: the message" "not unsafe, safe or interruptible"
                (and c (condition-message c))))

;; What compare saw at its last call: the current thread's status
;; and blocked-on, the disable count.
(define seen #f)

;; A qsort comparator of int32s. It records what it sees.
(define (compare a b)
  (let ([t (current-thread)])
    (set! seen (list (thread-status t) (thread-blocked-on t) (count-now))))
  (- (foreign-ref 'integer-32 a 0) (foreign-ref 'integer-32 b 0)))

;; compare as a C function pointer: a plain callable, and one with
;; __disable_interrupts (as (vhc runtime callback)'s). Locked for good.
(define plain-compare
  (let ([c (foreign-callable compare (uptr uptr) int)])
    (lock-object c)
    (foreign-callable-entry-point c)))
(define disabling-compare
  (let ([c (foreign-callable __disable_interrupts compare (uptr uptr) int)])
    (lock-object c)
    (foreign-callable-entry-point c)))

(define (qsort-of safety) (foreign-call "qsort" '(unlifted word word addr) 'void safety))

;; Sorts the int32s 2, 1 in a pinned bytevector with qsort q and
;; comparator cmp. Gives the result and what compare saw.
(define (sort-two! q cmp)
  (let ([bv (make-pinned-bytevector 8 0)])
    (bytevector-s32-native-set! bv 0 2)
    (bytevector-s32-native-set! bv 4 1)
    (set! seen #f)
    (q bv 2 4 cmp)
    (list (bytevector-s32-native-ref bv 0) (bytevector-s32-native-ref bv 4) seen)))

(check-equal! "safe qsort: status 10, 'foreign, count 1 in the callback"
              (list 1 2 (list status-blocked-on-foreign-call 'foreign 1))
              (sort-two! (qsort-of 'safe) plain-compare))
(check! "safe qsort: after" (after-call-ok?))
;; (vhc runtime callback)'s entry rule: a __disable_interrupts
;; callable from a safe call starts at count 2 (D306).
(check-equal! "safe qsort, __disable_interrupts: count 2"
              (list 1 2 (list status-blocked-on-foreign-call 'foreign 2))
              (sort-two! (qsort-of 'safe) disabling-compare))
(check-equal! "interruptible qsort: status 11"
              (list 1 2 (list status-blocked-on-foreign-call-interruptible 'foreign 1))
              (sort-two! (qsort-of 'interruptible) plain-compare))
(check-equal! "unsafe qsort: status 0, count 0"
              (list 1 2 (list status-running #f 0))
              (sort-two! (qsort-of 'unsafe) plain-compare))
(check-equal! "unsafe qsort, __disable_interrupts: count 1"
              (list 1 2 (list status-running #f 1))
              (sort-two! (qsort-of 'unsafe) disabling-compare))
(check! "qsort: after" (after-call-ok?))

;; The pinned rule: an unpinned byte array to a safe call is a Chez
;; error, before the window. Unsafe takes it (above).
(define safe-strlen (foreign-call "strlen" '(unlifted) 'int 'safe))

(check-equal! "safe: strlen of a pinned bytevector" 2
              (let ([bv (make-pinned-bytevector 3 0)])
                (bytevector-u8-set! bv 0 104)
                (bytevector-u8-set! bv 1 105)
                (safe-strlen bv)))
(let ([c (raised (lambda () (safe-strlen (bytevector 104 105 0))))])
  (check! "safe: unpinned, not a haskell exception"
          (and (condition? c) (not (haskell-exception? c))))
  (check-equal! "safe: unpinned, the message"
                "strlen: arg 0 of a safe call is not a pinned byte array"
                (and c (formatted c))))
(check! "safe: unpinned, after" (after-call-ok?))
(let ([c (raised (lambda ()
                   ((foreign-call "memcmp" '(addr unlifted word) 'int32 'safe)
                    (literal-address "ab") (bytevector 97 98) 2)))])
  (check-equal! "safe: unpinned, the arg's index"
                "memcmp: arg 1 of a safe call is not a pinned byte array"
                (and c (formatted c))))
(check! "interruptible: unpinned too"
        (condition? (raised (lambda ()
                              ((foreign-call "strlen" '(unlifted) 'int 'interruptible)
                               (bytevector 0))))))
(check! "interruptible: unpinned, after" (after-call-ok?))

;; A safe call inside a window: a Chez error, interrupts on after.
(let ([c (begin (disable-interrupts) (raised safe-getpid))])
  (check-equal! "safe: inside a window, the message" "a safe call inside a window"
                (and c (condition-message c)))
  (check! "safe: inside a window, after" (after-call-ok?)))

;; The hooks, wrapped with counters. safe-getpid was built before:
;; the wrapper still reaches the new hooks. An rts: entry called safe
;; takes none.
(let ([enters 0] [leaves 0])
  (dynamic-wind
   (lambda ()
     (set-safe-call-hooks! (lambda (status)
                             (set! enters (+ enters 1))
                             (safe-call-enter! status))
                           (lambda ()
                             (set! leaves (+ leaves 1))
                             (safe-call-leave!))))
   (lambda ()
     (check-equal! "hooks: rts_getThreadId called safe"
                   (thread-id (current-thread))
                   ((foreign-call "rts_getThreadId" '(unlifted) 'word64 'safe)
                    (current-thread)))
     (check-equal! "hooks: an rts: entry takes no hook" '(0 0) (list enters leaves))
     (safe-getpid)
     (check-equal! "hooks: a safe C call takes one of each" '(1 1) (list enters leaves))
     (getpid)
     (check-equal! "hooks: an unsafe call takes none" '(1 1) (list enters leaves)))
   (lambda () (set-safe-call-hooks! safe-call-enter! safe-call-leave!))))

;; errno across a safe call, as for unsafe ones.
(set-errno 12345)
(safe-getpid)
(check-equal! "safe: errno kept across getpid" 12345 (get-errno))
(check-equal! "safe: a failed read gives -1" -1
              ((foreign-call "read" '(int32 addr word) 'int64 'safe) -1 0 0))
(clobber-errno!)
(check-equal! "safe: getErrno after a failed read" ebadf (get-errno))
(set-errno 0)
(real-errno-set! 0)

;;; Dynamic calls (Note [Dynamic calls] in ffi.sls)

;; The address of libc function name.
(define (c-address name) ((foreign-label name 'function)))

(define getpid-address (c-address "getpid"))
(define labs-address (c-address "labs"))

(check-equal! "dynamic: unsafe labs" 5
              ((foreign-call-dynamic '(int) 'int 'unsafe) labs-address -5))
(check-equal! "dynamic: safe labs" 7
              ((foreign-call-dynamic '(int) 'int 'safe) labs-address -7))
(check! "dynamic: safe labs, after" (after-call-ok?))
(check-equal! "dynamic: safe getpid" (getpid)
              ((foreign-call-dynamic '() 'int32 'safe) getpid-address))
(check-equal! "dynamic: interruptible getpid" (getpid)
              ((foreign-call-dynamic '() 'int32 'interruptible) getpid-address))
(check! "dynamic: interruptible, after" (after-call-ok?))
(check-equal! "dynamic: a void result gives one value" 1
              (length (vals (lambda ()
                              ((foreign-call-dynamic '(addr) 'void 'unsafe)
                               (c-address "free") 0)))))

;; The status the C side sees: qsort through a dynamic call, with
;; compare looking at the thread.
(define (dynamic-qsort-of safety)
  (let ([q (foreign-call-dynamic '(unlifted word word addr) 'void safety)]
        [a (c-address "qsort")])
    (lambda (bv n size cmp) (q a bv n size cmp))))

(check-equal! "dynamic qsort, safe: status 10, 'foreign, count 1"
              (list 1 2 (list status-blocked-on-foreign-call 'foreign 1))
              (sort-two! (dynamic-qsort-of 'safe) plain-compare))
(check-equal! "dynamic qsort, interruptible: status 11"
              (list 1 2 (list status-blocked-on-foreign-call-interruptible 'foreign 1))
              (sort-two! (dynamic-qsort-of 'interruptible) plain-compare))
(check-equal! "dynamic qsort, unsafe: status 0, count 0"
              (list 1 2 (list status-running #f 0))
              (sort-two! (dynamic-qsort-of 'unsafe) plain-compare))
(check! "dynamic qsort: after" (after-call-ok?))

;; The hooks: one of each for a safe dynamic call, with its status,
;; none for an unsafe one.
(let ([statuses '()] [leaves 0]
      [safe (foreign-call-dynamic '() 'int32 'safe)]
      [interruptible (foreign-call-dynamic '() 'int32 'interruptible)]
      [unsafe (foreign-call-dynamic '() 'int32 'unsafe)])
  (dynamic-wind
   (lambda ()
     (set-safe-call-hooks! (lambda (status)
                             (set! statuses (cons status statuses))
                             (safe-call-enter! status))
                           (lambda ()
                             (set! leaves (+ leaves 1))
                             (safe-call-leave!))))
   (lambda ()
     (safe getpid-address)
     (interruptible getpid-address)
     (unsafe getpid-address)
     (check-equal! "dynamic hooks: the statuses, none for unsafe"
                   (list (list status-blocked-on-foreign-call
                               status-blocked-on-foreign-call-interruptible)
                         2)
                   (list (reverse statuses) leaves)))
   (lambda () (set-safe-call-hooks! safe-call-enter! safe-call-leave!))))

;; errno, as for a static call.
(for-each
 (lambda (safety)
   (let ([label (format "dynamic ~a" safety)]
         [read (foreign-call-dynamic '(int32 addr word) 'int64 safety)]
         [pid (foreign-call-dynamic '() 'int32 safety)])
     (set-errno 12345)
     (real-errno-set! 0)
     (pid getpid-address)
     (check-equal! (string-append label ": errno kept across getpid") 12345 (get-errno))
     (check-equal! (string-append label ": a failed read gives -1") -1
                   (read (c-address "read") -1 0 0))
     (clobber-errno!)
     (check-equal! (string-append label ": getErrno after a failed read") ebadf
                   (get-errno))
     (set-errno 0)
     (real-errno-set! 0)))
 '(unsafe safe))

;; The pinned rule. Unsafe takes an unpinned byte array.
(define strlen-address (c-address "strlen"))

(let ([c (raised (lambda ()
                   ((foreign-call-dynamic '(unlifted) 'int 'safe)
                    strlen-address (bytevector 104 105 0))))])
  (check! "dynamic safe: unpinned, not a haskell exception"
          (and (condition? c) (not (haskell-exception? c))))
  (check-equal! "dynamic safe: unpinned, the message"
                "dynamic: arg 0 of a safe call is not a pinned byte array"
                (and c (formatted c))))
(check! "dynamic safe: unpinned, after" (after-call-ok?))
(check-equal! "dynamic safe: a pinned one" 2
              (let ([bv (make-pinned-bytevector 3 0)])
                (bytevector-u8-set! bv 0 104)
                (bytevector-u8-set! bv 1 105)
                ((foreign-call-dynamic '(unlifted) 'int 'safe) strlen-address bv)))
(check-equal! "dynamic unsafe: unpinned is fine" 2
              ((foreign-call-dynamic '(unlifted) 'int 'unsafe)
               strlen-address (bytevector 104 105 0)))

;; The arity: the address, then one per rep.
(for-each
 (lambda (n)
   (check-equal! (format "dynamic arity ~a" n) (expt 2 (+ n 1))
                 (procedure-arity-mask
                  (foreign-call-dynamic (make-list n 'int) 'int 'unsafe))))
 '(0 1 2 3 4 5 6 9))
(let ([c (raised (lambda ()
                   ((foreign-call-dynamic '(int int int int int) 'int 'unsafe) 0 1 2)))])
  (check! "dynamic arity 5: a wrong count raises first"
          (and (condition? c)
               (contains? (condition-text c) "incorrect number of arguments 3"))))
(check-equal! "dynamic arity 5: select" 0
              ((foreign-call-dynamic '(int32 addr addr addr unlifted) 'int32 'unsafe)
               (c-address "select") 0 0 0 0 (make-bytevector 16 0)))

;; One maker per signature, made at the first call. The safety
;; counts; the address does not.
(let* ([n0 (dynamic-maker-cache-count)]
       [a (foreign-call-dynamic '(addr addr) 'int32 'unsafe)]
       [b (foreign-call-dynamic '(addr addr) 'int32 'unsafe)]
       [n1 (dynamic-maker-cache-count)]
       [x (literal-address "ab")]
       [y (literal-address "ab")])
  (check-equal! "dynamic makers: none at load" n0 n1)
  (check-equal! "dynamic makers: strcmp" 0 (a (c-address "strcmp") x y))
  (check-equal! "dynamic makers: strcoll" 0 (b (c-address "strcoll") x y))
  (check-equal! "dynamic makers: one per signature" (+ n0 1)
                (dynamic-maker-cache-count))
  ((foreign-call-dynamic '(addr addr) 'int32 'safe) (c-address "strcmp") x y)
  (check-equal! "dynamic makers: the safety counts" (+ n0 2)
                (dynamic-maker-cache-count)))

;; The order in the maker: the caller's body is one let that makes
;; the foreign procedure, and the errno write is inside it, so it
;; comes after (Note [Dynamic calls]). Safe and unsafe.
(define (tree-has? d x)
  (or (eq? d x) (and (pair? d) (or (tree-has? (car d) x) (tree-has? (cdr d) x)))))

(for-each
 (lambda (safety)
   (let* ([form (dynamic-maker-form '(unlifted int) 'int safety)]
          [caller (caddr form)]
          [body (cddr caller)])
     (check! (format "dynamic maker form, ~a: (lambda (fptr a0 a1) (let ...))" safety)
             (and (eq? (car caller) 'lambda)
                  (equal? (cadr caller) '(fptr a0 a1))
                  (= (length body) 1)
                  (eq? (car (car body)) 'let)))
     (let ([l (car body)])
       (check-equal! (format "dynamic maker form, ~a: the let makes p" safety)
                     '((p (foreign-procedure __errno fptr (u8* integer-64) integer-64)))
                     (cadr l))
       (check! (format "dynamic maker form, ~a: the errno write is inside" safety)
               (tree-has? (cddr l) 'foreign-set!)))))
 '(unsafe safe))

;; Bad reps and safety raise when the procedure is made.
(for-each
 (lambda (reps)
   (check-error! (format "dynamic: bad arg reps ~s" reps)
                 (lambda () (foreign-call-dynamic reps 'int 'unsafe))))
 '((zero) (lifted) (void) ("int") (addr . addr) addr))
(for-each
 (lambda (rep)
   (check-error! (format "dynamic: bad result rep ~s" rep)
                 (lambda () (foreign-call-dynamic '(addr) rep 'unsafe))))
 '(zero lifted unlifted "int" #f))
(let ([c (raised (lambda () (foreign-call-dynamic '(int) 'int 'sometimes)))])
  (check-equal! "dynamic: a bad safety raises at once"
                "not unsafe, safe or interruptible"
                (and c (condition-message c))))
(check-equal! "dynamic: the reps are checked by foreign-call-dynamic"
              'foreign-call-dynamic
              (condition-who
               (raised (lambda () (foreign-call-dynamic '(zero) 'int 'safe)))))

;;; Label literals (Note [Label literals])

;; The message of what thunk raises, or #f.
(define (raise-message thunk)
  (let ([c (raised thunk)])
    (and c (apply format (condition-message c) (condition-irritants c)))))

(let ([flags ((foreign-label "RtsFlags" 'data))])
  (check-equal! "label: RtsFlags is the data entry"
                (pinned-bytevector-address rts:RtsFlags) flags)
  (check-equal! "label: RtsFlags is 504 zero bytes" (make-list 504 0)
                (map (lambda (i) (foreign-ref 'unsigned-8 flags i)) (iota 504))))
(check-equal! "label: enabled_capabilities is u32 1" 1
              (foreign-ref 'unsigned-32 ((foreign-label "enabled_capabilities" 'data)) 0))
(check-equal! "label: environ, data, is C's" (foreign-entry "environ")
              ((foreign-label "environ" 'data)))
(check-equal! "label: free, a function, is libc's" (foreign-entry "free")
              ((foreign-label "free" 'function)))

(let ([p (foreign-label "free" 'function)])
  (check-equal! "label: the same address twice" (p) (p)))

(let ([missing (foreign-label "vhc_no_such_label" 'function)])
  (check! "label: a missing symbol: made" (procedure? missing))
  (let ([c (raised missing)])
    (check! "label: a missing symbol: not a haskell exception"
            (not (haskell-exception? c)))
    (check-equal! "label: a missing symbol: message"
                  "unresolved foreign symbol vhc_no_such_label" (raise-message missing)))
  (check! "label: a missing symbol: raises again" (condition? (raised missing))))

(check-equal! "label: an rts: procedure has no C address"
              "rts:backtraceFree has no C address"
              (raise-message (foreign-label "backtraceFree" 'function)))
(check-equal! "label: an rts: procedure as data has none either"
              "rts:getMonotonicNSec has no C address"
              (raise-message (foreign-label "getMonotonicNSec" 'data)))
(check-equal! "label: a data entry asked as a function"
              "rts:RtsFlags has no C address"
              (raise-message (foreign-label "RtsFlags" 'function)))

(check-error! "label: a bad kind" (lambda () (foreign-label "free" 'code)))
(check-error! "label: a bad name" (lambda () (foreign-label 'free 'function)))
(check-error! "label: an empty name" (lambda () (foreign-label "" 'data)))

;;; c-string->bytevector

(check-equal! "c-string->bytevector" (string->utf8 "é λ")
              (c-string->bytevector (literal-address "é λ")))
(check-equal! "c-string->bytevector, empty" (bytevector)
              (c-string->bytevector (literal-address "")))
(check-equal! "c-string->bytevector, raw bytes" (bytevector 255 65)
              (c-string->bytevector
               (string-literal-address (make-string-literal (bytevector 255 65)))))

;;; write-fd!

;; A pipe: write-fd! on its write end, read(2) on the other.
(let ([fds (make-bytevector 8 0)]
      [buf (make-bytevector 16 0)]
      [c-read (foreign-procedure-for "read" '(int32 unlifted word64) 'int64)]
      [c-close (foreign-procedure-for "close" '(int32) 'int32)])
  ((foreign-procedure-for "pipe" '(unlifted) 'int32) fds)
  (write-fd! (bytevector-s32-native-ref fds 4) (bytevector 104 105 255))
  (let ([n (c-read (bytevector-s32-native-ref fds 0) buf 16)])
    (check-equal! "write-fd!: the bytes" (bytevector 104 105 255)
                  (let ([r (make-bytevector n)]) (bytevector-copy! buf 0 r 0 n) r)))
  (c-close (bytevector-s32-native-ref fds 0))
  (c-close (bytevector-s32-native-ref fds 4)))
(check-equal! "write-fd!: a bad fd is quiet, one value" 1
              (length (call-with-values (lambda () (write-fd! -1 (bytevector 1))) list)))

;;; delay#, waitRead#, waitWrite#

(define c-open (foreign-call "open" '(unlifted int32) 'int32))
(define c-close (foreign-call "close" '(int32) 'int32))
(define dev-null (bytevector 47 100 101 118 47 110 117 108 108 0))

;; Ms for thunk to run, by the real clock.
(define (elapsed-ms thunk)
  (let ([t0 (real-time)])
    (thunk)
    (- (real-time) t0)))

(let ([ms (elapsed-ms (lambda () (prim:delay^ 20000)))])
  (check! "delay# waits" (>= ms 19))
  (check! "delay# stops" (< ms 1000)))
(check-equal! "delay# 0 returns" 1
              (length (call-with-values (lambda () (prim:delay^ 0)) list)))
(check! "delay# of a negative time returns at once"
        (< (elapsed-ms (lambda () (prim:delay^ -5000000))) 1000))

;; /dev/null is always ready.
(let ([fd (c-open dev-null 0)])
  (check! "open /dev/null" (>= fd 0))
  (check-equal! "waitRead# on a ready fd returns" 1
                (length (call-with-values (lambda () (prim:waitRead^ fd)) list)))
  (check-equal! "waitWrite# on a ready fd returns" 1
                (length (call-with-values (lambda () (prim:waitWrite^ fd)) list)))
  ;; poll succeeds here. rt-timers.ss tests errno across a poll that
  ;; fails with EINTR.
  (set-errno 77)
  (prim:waitRead^ fd)
  (check-equal! "waitRead# on a ready fd leaves errno as it was" 77 (get-errno))
  (set-errno 0)
  (c-close fd))

;; An unused fd: poll gives POLLNVAL, not an error: it returns.
(check-equal! "waitRead# on an unused fd returns" 1
              (length (call-with-values (lambda () (prim:waitRead^ 987654)) list)))

;; A negative fd raises before poll (GHC exits).
(check! "waitRead# on a negative fd raises"
        (condition? (raised (lambda () (prim:waitRead^ -1)))))
(check! "waitWrite# on a negative fd raises"
        (condition? (raised (lambda () (prim:waitWrite^ -1)))))

;;; Missing symbols fail at the first call (D116)

(define missing (foreign-call "vhc_no_such_symbol" '(int) 'int))

(check! "a missing symbol: made" (procedure? missing))

(let ([c (raised (lambda () (missing 1)))])
  (check! "a missing symbol: raises" (condition? c))
  (check! "a missing symbol: not a haskell exception" (not (haskell-exception? c)))
  (check-equal! "a missing symbol: message"
                "unresolved foreign symbol vhc_no_such_symbol"
                (apply format (condition-message c) (condition-irritants c))))

(check! "a missing symbol: raises again" (condition? (raised (lambda () (missing 1)))))

;; debugLn is in GHC's RTS, not here: the module loads, the call fails.
(define debug-ln (foreign-call "debugLn" '(unlifted) 'void))

(check! "debugLn: made" (procedure? debug-ln))
(check! "debugLn: fails when called"
        (condition? (raised (lambda () (debug-ln (bytevector 104 105 0))))))

;;; Bad reps are refused when the call is made

(for-each
 (lambda (reps)
   (check-error! (format "bad arg reps ~s" reps)
                 (lambda () (foreign-call "strlen" reps 'int))))
 '((zero) (lifted) (tuple) (sum) (void) ("int") (addr . addr) addr))

(for-each
 (lambda (rep)
   (check-error! (format "bad result rep ~s" rep)
                 (lambda () (foreign-call "strlen" '(addr) rep))))
 '(zero lifted unlifted tuple sum "int" #f))

(check-error! "bad name" (lambda () (foreign-call 'strlen '(addr) 'int)))
(check-equal! "foreign-procedure-for names itself" 'foreign-procedure-for
              (condition-who
               (raised (lambda () (foreign-procedure-for "strlen" '(zero) 'int)))))
(check-error! "empty name" (lambda () (foreign-call "" '(addr) 'int)))

;;; Arity

(for-each
 (lambda (n)
   (check-equal! (format "arity ~a" n) (expt 2 n)
                 (procedure-arity-mask
                  (foreign-call "vhc_no_such_symbol" (make-list n 'int) 'int))))
 '(0 1 2 3 4 5 6 9))

;; The wrapper checks the count before it looks the symbol up.
(define five (foreign-call "vhc_no_such_symbol" '(int int int int int) 'int))

(let ([c (raised (lambda () (five 1 2)))])
  (check! "arity 5: a wrong count raises" (condition? c))
  (check! "arity 5: the count is checked first"
          (contains? (condition-text c) "incorrect number of arguments 2")))

;; A real 5-arg call: select with no fds and a zero timeout (a zeroed
;; struct timeval, 16 bytes) returns 0 at once.
(check-equal! "arity 5: select" 0
              ((foreign-call "select" '(int32 addr addr addr unlifted) 'int32)
               0 0 0 0 (make-bytevector 16 0)))

;;; The cache

(check! "one procedure per signature"
        (eq? (foreign-procedure-for "strlen" '(addr) 'int)
             (foreign-procedure-for "strlen" '(addr) 'int)))
(check! "int and int64 share it"
        (eq? (foreign-procedure-for "strlen" '(addr) 'int)
             (foreign-procedure-for "strlen" '(addr) 'int64)))
(check! "another signature, another procedure"
        (not (eq? (foreign-procedure-for "strlen" '(addr) 'int)
                  (foreign-procedure-for "strlen" '(unlifted) 'int))))

;;; C finalizers

;; Two C entry points that log their args. Locked for good: the code
;; objects must not move or die.
(define c-log '())
(define c-one
  (let ([c (foreign-callable (lambda (p) (set! c-log (cons (list p) c-log)))
                             (uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))
(define c-two
  (let ([c (foreign-callable (lambda (e p) (set! c-log (cons (list e p) c-log)))
                             (uptr uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))

(call-c-finalizer c-one 11 0 22)
(call-c-finalizer c-two 33 1 44)
(check-equal! "call-c-finalizer: flag 0 is f(ptr), else f(eptr, ptr)"
              '((11) (44 33)) (reverse c-log))

;;; RTS panic entries

;; The haskell-panic-message and condition-message of what (thunk)
;; raises, if it is a panic.
;; A panic is not a Haskell exception: catch# lets it through.
(define (panic-raise thunk)
  (let ([c (raised thunk)])
    (if (and c (haskell-panic? c) (not (haskell-exception? c)))
        (list (haskell-panic-message c) (condition-message c))
        (list 'not-a-panic c))))

(check-equal! "stg_paniczh" '("boom" "boom")
              (panic-raise (lambda () (rts:stg_paniczh (literal-address "boom")))))
(check-equal! "stg_paniczh, UTF-8" '("é λ" "é λ")
              (panic-raise (lambda () (rts:stg_paniczh (literal-address "é λ")))))
(check-equal! "stg_paniczh, a bad UTF-8 byte" '("\xFFFD;A" "\xFFFD;A")
              (panic-raise
               (lambda ()
                 (rts:stg_paniczh
                  (string-literal-address (make-string-literal (bytevector 255 65)))))))
(check-equal! "stg_paniczh, empty" '("" "")
              (panic-raise (lambda () (rts:stg_paniczh (literal-address "")))))
(check-equal! "stg_absentErrorzh"
              '("Oops!  Entered absent arg x" "Oops!  Entered absent arg x")
              (panic-raise (lambda () (rts:stg_absentErrorzh (literal-address "x")))))
(check! "stg_paniczh: shows its text"
        (let ([c (raised (lambda () (rts:stg_paniczh (literal-address "boom"))))])
          (contains? (condition-text c) "boom")))

;; The payload and message of what (thunk) raises, if it is a Haskell
;; exception.
(define (haskell-raise thunk)
  (let ([c (raised thunk)])
    (if (and c (haskell-exception? c))
        (list (haskell-exception-payload c) (condition-message c))
        (list 'not-haskell c))))

;;; Raises

(check-equal! "raiseDivZero#" '(divZero "divide by zero")
              (haskell-raise prim:raiseDivZero^))
(check-equal! "raiseOverflow#" '(overflow "arithmetic overflow")
              (haskell-raise prim:raiseOverflow^))
(check-equal! "raiseUnderflow#" '(underflow "arithmetic underflow")
              (haskell-raise prim:raiseUnderflow^))
(for-each
 (lambda (f)
   (check-equal! "a raise takes no args" 1 (procedure-arity-mask f)))
 (list prim:raiseDivZero^ prim:raiseOverflow^ prim:raiseUnderflow^))

;;; reallyUnsafePtrEquality#

(define ptr-eq prim:reallyUnsafePtrEquality^)

(define p-rtd (make-con-rtd "main:Ffi.P#0a1b" 'P 1))
(define make-p (record-constructor (make-record-constructor-descriptor p-rtd #f #f)))

(let ([r (make-p 1)])
  (check-equal! "ptrEq: the same record" 1 (ptr-eq r r)))
(check-equal! "ptrEq: equal records" 0 (ptr-eq (make-p 1) (make-p 1)))
(check-equal! "ptrEq: equal fixnums" 1 (ptr-eq 5 5))
(let* ([t (make-thunk1 (lambda (t fv1) (make-p fv1)) 7)]
       [v (force-thunk t)])
  (check-equal! "ptrEq: a thunk and its value" 0 (ptr-eq t v)))

;;; dataToTag

(check! "dataToTagSmall# is data->tag" (eq? prim:dataToTagSmall^ data->tag))
(check! "dataToTagLarge# is data->tag" (eq? prim:dataToTagLarge^ data->tag))

(register-tag-table! 'FfiT (list (cons 0 0) (cons p-rtd 1)))
(check-equal! "dataToTagSmall# of a record" 1 (prim:dataToTagSmall^ (make-p 0)))
(check-equal! "dataToTagLarge# of a nullary" 0 (prim:dataToTagLarge^ 0))
