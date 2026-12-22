;;; RTS functions that base calls by ccall (spec §8.7, §8.9,
;;; docs/runtime.md). There is no C RTS: each one is a Scheme
;;; procedure rts:L, L the C label. foreign-call finds it by name
;;; (Note [RTS dispatch] in (vhc runtime ffi)). Other libraries have
;;; their own rts: entries (thread, stable, primops-float...); these
;;; are the ones with no better home.
;;;
;;; The values are those of GHC's non-threaded RTS. Args and results
;;; follow the ccall's reps: an addr is an integer address, a bool
;;; result is 0 or 1, a void result is (void).
;;;
;;; Two entries are data, not functions: base reads them through a
;;; label literal (&RtsFlags). See Data entries at the end.
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - top-level variables that are set! (the main thread's Weak#, the
;;;   exit hook for the C finalizers, the IO manager fds, the argv
;;;   images and their source, the last arena id, the user handler
;;;   count, the install-signal-handlers flag, the deadlock exit's
;;;   flag), a top-level mutable vector (the five stores) and
;;;   top-level hashtables (signal actions, reset signals, file locks,
;;;   arenas). They are the RTS's own globals. They change in
;;;   interrupt windows (Note [RTS state windows]); M12 needs a lock;
;;; - unset values: the fds start at -1, the main Weak# and the argv
;;;   images at #f, as in the C RTS;
;;; - reset-stores-for-tests!, reset-argv-for-tests!,
;;;   reset-signals-for-tests!, reset-locks-for-tests!,
;;;   reset-exit-for-tests!, exit-state and cmdline->argv, exports
;;;   only the tests use;
;;; - guard, in read-cmdline: no /proc means the fallback;
;;; - the C constants (signal numbers, SIG_UNBLOCK, the sigset_t and
;;;   siginfo_t sizes, STG_SIG_*) come from (vhc runtime platform),
;;;   generated into build/gen by tools/rts-platform.sh (spec §14
;;;   item 26);
;;; - the RTS_FLAGS size, the RTSStats size and the arena block size,
;;;   fixed for GHC 9.14.1 on x86_64: they change only with the
;;;   pinned GHC;
;;; - two exports that are bytevectors, not procedures (Data entries);
;;; - the rts: names are not kebab-case: they are the RTS labels;
;;; - most entries have no comment each: a section comment says what
;;;   they do, and the GHC header has the rest.
(library (vhc runtime rts)
  (export
    ;; Constants
    rts:rtsSupportsBoundThreads rts:rts_isThreaded rts:getRTSStatsEnabled
    rts:getNumberOfProcessors
    ;; Threads
    rts:rts_setMainThread rts:setAllocLimitKill rts:forkOS_createThread
    ;; Clock and GC
    rts:getMonotonicNSec rts:getRTSStats
    ;; Stores
    rts:getOrSetGHCConcSignalSignalHandlerStore
    rts:getOrSetSystemEventThreadEventManagerStore
    rts:getOrSetSystemEventThreadIOManagerThreadStore
    rts:getOrSetSystemTimerThreadEventManagerStore
    rts:getOrSetSystemTimerThreadIOManagerThreadStore
    reset-stores-for-tests!
    ;; IO manager fds
    rts:setIOManagerControlFd rts:setTimerManagerControlFd rts:setIOManagerWakeupFd
    ;; Profiler, eventlog, IPE, libdw
    rts:startProfTimer rts:stopProfTimer rts:startHeapProfTimer rts:stopHeapProfTimer
    rts:requestHeapCensus rts:requestTickyCounterSamples rts:flushEventLog
    rts:lookupIPE
    rts:libdwGetBacktrace rts:libdwLookupLocation rts:libdwPoolTake rts:libdwPoolClear
    rts:libdwPoolRelease rts:backtraceFree
    ;; Program arguments
    rts:getProgArgv rts:setProgArgv rts:getFullProgArgv
    set-program-arguments! split-program-arguments! cmdline->argv reset-argv-for-tests!
    sync-prog-name-to-c!
    ;; Messages
    write-stderr-line! error-belch! rts:reportStackOverflow rts:reportHeapOverflow
    rts:setNumCapabilities
    ;; Memory
    physical-memory-bytes
    ;; Exit
    flush-std-handles! set-exit-c-finalizers! no-threads-exit!
    reset-exit-for-tests! exit-state
    rts:shutdownHaskellAndExit rts:shutdownHaskellAndSignal
    ;; Signals
    rts:stg_sig_install install-default-signal-handlers! reset-signals-for-tests!
    any-user-handlers? install-signal-handlers? set-install-signal-handlers!
    reset-default-signal-handlers! init-signal-handlers!
    ;; File locks
    rts:lockFile rts:unlockFile reset-locks-for-tests!
    ;; Arenas
    rts:newArena rts:arenaAlloc rts:arenaFree
    ;; Wrappers
    rts:freeHaskellFunctionPtr
    ;; Data entries
    rts:RtsFlags rts:enabled_capabilities)
  (import (chezscheme)
          (only (vhc runtime prims) make-pinned-bytevector pinned-bytevector-address
                exact-stack-words)
          (only (vhc runtime exception) flush-std-handles-name raise-haskell-panic
                run-handlers-ptr-name)
          (only (vhc runtime control) prim:catch^)
          (only (vhc runtime thunk) whnf)
          (only (vhc runtime apply) apply3)
          (only (vhc runtime thread) current-thread thread-label-set!)
          (only (vhc runtime sched) prim:yield^ run-queue-length
                set-alloc-limit-flags! spawn-thread!)
          (only (vhc runtime ffi) foreign-procedure-for c-string->bytevector write-fd!)
          (only (vhc runtime rtsflags) split-rts-args)
          (only (vhc runtime stats) stats-exit-start! stats-report! monotonic-ns)
          (vhc runtime platform))

  #| Note [RTS state windows]

  GHC's non-threaded RTS never switches threads inside a C RTS
  function: switches happen only at heap checks in Haskell code. Our
  rts: entries and primops are Scheme, with interrupt checks at calls
  and loop heads, and the timer can switch threads at any of them
  (Note [The timer] in (vhc runtime sched)). So every entry or primop
  that reads and then writes runtime state does that part in a
  window: disable-interrupts to enable-interrupts. That is where GHC
  -threaded takes its lock. The rules are those of Note [Windows in
  sched] and Note [Interrupt windows] in (vhc runtime
  primops-bytearray):
  - checks, C calls, eval, and anything that can raise or block run
    outside the window. The window looks again and commits;
  - allocation in a window is fine: a full heap aborts in Chez, it
    doesn't raise;
  - the collect-request-handler never runs in a window: Chez runs it
    only at a check with the count at 0.

  Equal hashtables lose inserts without a window: equal-hash has
  interrupt checks, and another insert's resize in between drops the
  write. Eq and eqv tables have no check inside one operation on Chez
  10.4.1, but a ref then a set! has one between them. Chez promises
  nothing here, so they get windows too.

  The windows: stable pointers and names (stable), the static pointer
  table (spt), weak pointers (weak), the foreign procedure caches
  (ffi), the portable pinned-table (prims), the -s samples (stats),
  and here: the stores, the signal actions, the file locks, the
  arenas and the lazy build of the argv images. The signal windows
  make C calls (signal(2), sigaction): Note [Signals] says why.

  No window:
  - tables written only at load, before main: data's tags, ffi's
    literals;
  - lazy caches where a race only does the work twice (ffi's
    libc-loaded? and errno address, a call site's procedure);
  - a single set! with no read before it: the main thread's Weak#,
    sched's allocation-limit flags, the IO manager fds, setProgArgv;
  - the exit path: only the main thread gets there.
  |#

  ;;; Constants
  ;;; No bound threads, not threaded, no stats (no +RTS -T), one
  ;;; processor (rts/posix/OSThreads.c without THREADED_RTS).

  (define (rts:rtsSupportsBoundThreads) 0)

  (define (rts:rts_isThreaded) 0)

  (define (rts:getRTSStatsEnabled) 0)

  (define (rts:getNumberOfProcessors) 1)

  ;;; Threads

  ;; The main thread's Weak#, from rts_setMainThread (GHC's
  ;; topHandlerPtr, rts/TopHandler.c). GHC reads it to throw
  ;; HeapOverflow to main (-M). Nothing reads it yet: the deadlock
  ;; step doesn't (D297).
  (define main-thread-weak #f)

  ;; rts_setMainThread: keeps w, an unlifted Weak#.
  (define (rts:rts_setMainThread w)
    (set! main-thread-weak w))

  ;; setAllocLimitKill(shouldKill, shouldHook) (rts/Schedule.c): sets
  ;; sched's two flags, GHC's allocLimitKill (true by default) and
  ;; allocLimitRunHook (Note [The allocation limit] in (vhc runtime
  ;; sched)). The args are word8 bools.
  (define (rts:setAllocLimitKill kill hook)
    (set-alloc-limit-flags! kill hook))

  ;; forkOS_createThread: -1, as GHC's non-threaded RTS. base never
  ;; calls it: forkOS checks rtsSupportsBoundThreads first.
  (define (rts:forkOS_createThread sp) -1)

  ;;; Clock and GC

  ;; getMonotonicNSec: the monotonic clock in ns (GHC's
  ;; CLOCK_MONOTONIC). The same clock as delay#.
  (define (rts:getMonotonicNSec) (monotonic-ns))

  ;; The GC entries (performGC and friends) are in (vhc runtime gc).

  ;; sizeof(RTSStats) (rts/include/RtsAPI.h).
  (define rts-stats-size 376)

  ;; getRTSStats: zeroes the RTSStats at addr. base only calls it when
  ;; getRTSStatsEnabled is 1, so never for now.
  (define (rts:getRTSStats addr)
    (let loop ([off 0])
      (when (< off rts-stats-size)
        (foreign-set! 'unsigned-64 addr off 0)
        (loop (+ off 8)))))

  ;;; Stores
  ;;; base keeps a few CAFs once per process in RTS globals
  ;;; (rts/Globals.c). Each getOrSet*Store takes a StablePtr# (an
  ;;; integer): the first non-0 one wins and is kept, later calls get
  ;;; it back. 0 means empty.

  ;; The five slots, in the order of the exports.
  (define stores (make-vector 5 0))

  ;; The value of slot i: ptr if it was empty. A window, as GHC's
  ;; globalStoreLock: else two callers could each get their own.
  ;; eqv?, not =: = raises on a non-number, and nothing in a window
  ;; may raise.
  (define (get-or-set! i ptr)
    (disable-interrupts)
    (when (eqv? (vector-ref stores i) 0)
      (vector-set! stores i ptr))
    (let ([v (vector-ref stores i)])
      (enable-interrupts)
      v))

  ;; Test only: empties the five slots. A test that fills them calls
  ;; it before and after, so later tests (and base's sharedCAF) never
  ;; see its fake pointers.
  (define (reset-stores-for-tests!)
    (vector-fill! stores 0))

  (define (rts:getOrSetGHCConcSignalSignalHandlerStore ptr)
    (get-or-set! 0 ptr))

  (define (rts:getOrSetSystemEventThreadEventManagerStore ptr)
    (get-or-set! 1 ptr))

  (define (rts:getOrSetSystemEventThreadIOManagerThreadStore ptr)
    (get-or-set! 2 ptr))

  (define (rts:getOrSetSystemTimerThreadEventManagerStore ptr)
    (get-or-set! 3 ptr))

  (define (rts:getOrSetSystemTimerThreadIOManagerThreadStore ptr)
    (get-or-set! 4 ptr))

  ;;; IO manager fds
  ;;; base's IO manager tells the RTS its control fds
  ;;; (rts/IOInterface.h). They are kept; M3 has no IO manager thread
  ;;; to wake.

  (define io-manager-control-fd -1)
  (define timer-manager-control-fd -1)
  (define io-manager-wakeup-fd -1)

  ;; setIOManagerControlFd: cap is always 0 here.
  (define (rts:setIOManagerControlFd cap fd)
    (set! io-manager-control-fd fd))

  (define (rts:setTimerManagerControlFd fd)
    (set! timer-manager-control-fd fd))

  (define (rts:setIOManagerWakeupFd fd)
    (set! io-manager-wakeup-fd fd))

  ;;; Profiler, eventlog, IPE, libdw
  ;;; No profiler, eventlog, info tables or libdw: no-ops, and NULL or
  ;;; "not found" results, as GHC built without them (rts/Libdw.c,
  ;;; rts/IPE.c). libdwPoolRelease and backtraceFree are only used as
  ;;; labels (finalizers M3 never runs).

  (define (rts:startProfTimer) (void))

  (define (rts:stopProfTimer) (void))

  (define (rts:startHeapProfTimer) (void))

  (define (rts:stopHeapProfTimer) (void))

  (define (rts:requestHeapCensus) (void))

  (define (rts:requestTickyCounterSamples) (void))

  (define (rts:flushEventLog cap) (void))

  ;; lookupIPE: false, no entry found.
  (define (rts:lookupIPE info ipe) 0)

  (define (rts:libdwGetBacktrace session) 0)

  ;; libdwLookupLocation: 1, the error code of GHC's stub.
  (define (rts:libdwLookupLocation session loc pc) 1)

  (define (rts:libdwPoolTake) 0)

  (define (rts:libdwPoolClear) (void))

  (define (rts:libdwPoolRelease session) (void))

  (define (rts:backtraceFree bt) (void))

  ;;; Program arguments
  ;;; base reads argv through getProgArgv (getArgs, getProgName) and
  ;;; changes it through setProgArgv (withArgs). rts/RtsFlags.c.
  ;;;
  ;;; An image is argv as C has it: one pinned C string (bytes and a
  ;;; NUL) per arg, and a pinned table of their addresses with a final
  ;;; 0. There are two: prog-image, which setProgArgv replaces, and
  ;;; full-image, which never changes (getFullProgArgv).
  ;;;
  ;;; hs-main builds them with split-program-arguments!: full-image has
  ;;; every arg, prog-image has them without the +RTS blocks, as GHC's
  ;;; setFullProgArgv and setProgArgv (Note [RTS args] in (vhc runtime
  ;;; rtsflags)). Anything else (vhc-run NAMEs, the tests) builds them
  ;;; at the first use, both with every arg. The args come from
  ;;; argv-source if set-program-arguments! gave one, else from the
  ;;; process (default-argv).

  ;; argc, the C strings (kept alive here) and the table.
  (define-record-type image
    (fields count strings table)
    (sealed #t))

  ;; The size of a C pointer.
  (define ptr-size (foreign-sizeof 'uptr))

  ;; A new image of the args bvs (bytevectors, no NUL).
  (define (bytes->image bvs)
    (let* ([strs (map (lambda (bv)
                        (let* ([n (bytevector-length bv)]
                               [s (make-pinned-bytevector (+ n 1) 0)])
                          (bytevector-copy! bv 0 s 0 n)
                          s))
                      bvs)]
           [table (make-pinned-bytevector (* ptr-size (+ (length strs) 1)) 0)]
           [base (pinned-bytevector-address table)])
      (let loop ([i 0] [ss strs])
        (unless (null? ss)
          (foreign-set! 'uptr base (* i ptr-size) (pinned-bytevector-address (car ss)))
          (loop (+ i 1) (cdr ss))))
      (make-image (length strs) strs table)))

  ;; The args from set-program-arguments!, as bytevectors, or #f.
  (define argv-source #f)

  ;; The two images, #f until the first use.
  (define prog-image #f)
  (define full-image #f)

  ;; Builds the two images if they are not there yet, and pushes the
  ;; program name to C. Lazy init: the callers that only read
  ;; (prog-name) keep their names without !. The images are built
  ;; outside the window and put in only if still missing, so a racing
  ;; setProgArgv is not overwritten.
  (define (ensure-images!)
    (unless prog-image
      (let* ([args (or argv-source (default-argv))]
             [prog (bytes->image args)]
             [full (bytes->image args)])
        (disable-interrupts)
        (unless prog-image
          (set! prog-image prog)
          (set! full-image full))
        (enable-interrupts)
        (sync-prog-name-to-c!))))

  ;; The args of this process, as bytevectors. Chez's (command-line)
  ;; has decoded them already, but base wants the raw bytes (it
  ;; decodes them itself). So: the last (length (command-line))
  ;; entries of /proc/self/cmdline. Under `scheme --script EXE args`
  ;; they are EXE and args.
  (define (default-argv)
    (cmdline->argv (read-cmdline) (command-line)))

  ;; bytes is /proc/self/cmdline (NUL-terminated entries) or #f, and
  ;; strings is (command-line). The last (length strings) entries of
  ;; bytes, if each one decodes (bad bytes as U+FFFD, as Chez does) to
  ;; its string. Else strings as UTF-8: no /proc, too few entries, or
  ;; a (command-line) that is not the real argv (the REPL gives (""),
  ;; a tool may parameterize it). Exported for the tests.
  (define (cmdline->argv bytes strings)
    (let* ([n (length strings)]
           [entries (if bytes (split-at-nul bytes) '())]
           [m (length entries)]
           [picked (if (>= m n) (list-tail entries (- m n)) '())])
      (if (and (>= m n)
               (for-all (lambda (bv str) (string=? (utf8->string bv) str))
                        picked strings))
          picked
          (map string->utf8 strings))))

  ;; The NUL-terminated pieces of bv. A last piece with no NUL counts
  ;; too.
  (define (split-at-nul bv)
    (let ([len (bytevector-length bv)])
      (let loop ([i 0] [start 0] [acc '()])
        (cond
          [(= i len)
           (reverse (if (< start len) (cons (sub-bytevector bv start len) acc) acc))]
          [(= (bytevector-u8-ref bv i) 0)
           (loop (+ i 1) (+ i 1) (cons (sub-bytevector bv start i) acc))]
          [else (loop (+ i 1) start acc)]))))

  ;; The bytes of bv from start to end.
  (define (sub-bytevector bv start end)
    (let ([r (make-bytevector (- end start))])
      (bytevector-copy! bv start r 0 (- end start))
      r))

  ;; The bytes of /proc/self/cmdline, or #f if it can't be read.
  (define (read-cmdline)
    (guard (e [(i/o-error? e) #f])
      (let* ([p (open-file-input-port "/proc/self/cmdline")]
             [bv (get-bytevector-all p)])
        (close-port p)
        (if (eof-object? bv) (bytevector) bv))))

  ;; Sets the args the images start from, for a tool that runs a
  ;; program with its own args (hs-main). strings are encoded
  ;; as UTF-8. Raises once the images are built: call it first.
  (define (set-program-arguments! strings)
    (when prog-image
      (error 'set-program-arguments! "too late: argv is in use"))
    (set! argv-source (map string->utf8 strings)))

  ;; Builds the two images now, splitting off the +RTS blocks (Note
  ;; [RTS args] in (vhc runtime rtsflags)). Gives two values: the
  ;; program's args (argv[0] first) and the RTS args, as bytevectors.
  ;; hs-main calls it at start. Raises once the images are built.
  (define (split-program-arguments!)
    (when prog-image
      (error 'split-program-arguments! "too late: argv is in use"))
    (let ([args (or argv-source (default-argv))])
      (let-values ([(prog rts) (split-rts-args args)])
        (set! prog-image (bytes->image prog))
        (set! full-image (bytes->image args))
        (sync-prog-name-to-c!)
        (values prog rts))))

  ;; Test only: forgets the images and the source, so a later
  ;; set-program-arguments! works again. rt-rts.ss calls it at its
  ;; end.
  (define (reset-argv-for-tests!)
    (set! argv-source #f)
    (set! prog-image #f)
    (set! full-image #f))

  ;; Writes img's argc at argc-addr and its table's address at
  ;; argv-addr. A 0 address is skipped, as GHC does.
  (define (write-argv! img argc-addr argv-addr)
    (unless (= argc-addr 0)
      (foreign-set! 'int argc-addr 0 (image-count img)))
    (unless (= argv-addr 0)
      (foreign-set! 'uptr argv-addr 0 (pinned-bytevector-address (image-table img)))))

  (define (rts:getProgArgv argc-addr argv-addr)
    (ensure-images!)
    (write-argv! prog-image argc-addr argv-addr))

  (define (rts:getFullProgArgv argc-addr argv-addr)
    (ensure-images!)
    (write-argv! full-image argc-addr argv-addr))

  ;; setProgArgv: a new prog-image with copies of the argc C strings
  ;; at argv-addr. They are read first: they may be in the old image.
  ;; The old one is then dropped, as GHC frees it.
  (define (rts:setProgArgv argc argv-addr)
    (ensure-images!)
    (let ([args (map (lambda (i)
                       (c-string->bytevector
                        (foreign-ref 'uptr argv-addr (* i ptr-size))))
                     (iota (max argc 0)))])
      (set! prog-image (bytes->image args))
      (sync-prog-name-to-c!)))

  ;; GHC's prog_name: the bytes of argv[0] after the last /, or
  ;; empty with no args (rts/RtsFlags.c setProgName).
  (define (prog-name)
    (ensure-images!)
    (let ([strs (image-strings prog-image)])
      (if (null? strs)
          (bytevector)
          (let* ([s (car strs)]
                 [end (- (bytevector-length s) 1)])
            (let loop ([i end])
              (cond
                [(= i 0) (sub-bytevector s 0 end)]
                [(= (bytevector-u8-ref s (- i 1)) (char->integer #\/))
                 (sub-bytevector s i end)]
                [else (loop (- i 1))]))))))

  ;; Pushes (prog-name) to the C seed's prog_name, so C's errorBelch
  ;; prints the same prefix (D246). Does nothing when libvhcrts is not
  ;; loaded, or while the images are not built: it never builds them,
  ;; so set-program-arguments! still works after it. ensure-images!
  ;; calls it when it builds them, and setProgArgv after each change,
  ;; as GHC's setProgArgv calls setProgName. hs-main ((vhc runtime
  ;; entry)) calls it after loading the --native libraries, for images
  ;; built before.
  (define (sync-prog-name-to-c!)
    (when (and prog-image (foreign-entry? "vhc_rts_set_prog_name"))
      (let* ([set-name (foreign-procedure-for "vhc_rts_set_prog_name" '(unlifted) 'void)]
             [name (prog-name)]
             [n (bytevector-length name)]
             ;; name and a NUL.
             [c-name (make-bytevector (+ n 1) 0)])
        (bytevector-copy! name 0 c-name 0 n)
        (set-name c-name))))

  ;;; Messages
  ;;; GHC's errorBelch: `<prog-name>: <msg>\n` on stderr
  ;;; (rts/RtsMessages.c rtsErrorMsgFn). It goes through write(2):
  ;;; no buffer, so it lands in order with base's own fd 2 writes.

  ;; Writes `prefix: msg\n` to fd 2 with write-fd!. prefix is a
  ;; bytevector, msg a string (written as UTF-8). error-belch! uses
  ;; it, and so do hs-main's own messages.
  (define (write-stderr-line! prefix msg)
    (write-fd! 2 (call-with-bytevector-output-port
                  (lambda (p)
                    (put-bytevector p prefix)
                    (put-bytevector p (string->utf8 ": "))
                    (put-bytevector p (string->utf8 msg))
                    (put-u8 p (char->integer #\newline))))))

  ;; Writes `<prog-name>: msg\n` to fd 2. msg is a string, written as
  ;; UTF-8. hs-main uses it too, for a main thread that died.
  (define (error-belch! msg)
    (write-stderr-line! (prog-name) msg))

  ;; reportStackOverflow: GHC's StackOverflowHook text for
  ;; -rtsopts=all (rts/hooks/StackOverflow.c): every VHC program takes
  ;; -K. The size is the current thread's stack now, in bytes (GHC's
  ;; tot_stack_size at the report, after the unwind; Note [The stack
  ;; limit] in (vhc runtime sched)). 0 in the portable variant. t is
  ;; the thread: base passes the current one.
  (define (rts:reportStackOverflow t)
    (let ([words (or (exact-stack-words) 0)])
      (error-belch! (string-append "Stack space overflow: current size "
                                   (number->string (* words 8)) " bytes."))
      (error-belch! "Use `+RTS -Ksize -RTS' to increase it.")))

  ;; GHC's getPhysicalMemorySize (rts/posix/OSMem.c):
  ;; sysconf(_SC_PHYS_PAGES) * sysconf(_SC_PAGESIZE), 0 if sysconf
  ;; fails.
  (define (physical-memory-bytes)
    (let* ([sysconf (foreign-procedure-for "sysconf" '(int32) 'int64)]
           [pages (sysconf sc-phys-pages)]
           [size (sysconf sc-pagesize)])
      (if (or (< pages 0) (< size 0)) 0 (* pages size))))

  ;; reportHeapOverflow: GHC's OutOfHeapHook with no -M
  ;; (rts/hooks/OutOfHeap.c). The message ends in \n, so we print an
  ;; empty line too.
  (define (rts:reportHeapOverflow)
    (error-belch! "Out of memory\n"))

  ;; setNumCapabilities: one capability only. Any other n gets GHC's
  ;; non-threaded message (rts/Schedule.c).
  (define (rts:setNumCapabilities n)
    (unless (= n 1)
      (error-belch! "setNumCapabilities: not supported in the non-threaded RTS")))

  ;;; Exit
  ;;; base's topHandler ends the program with shutdownHaskellAndExit
  ;;; or shutdownHaskellAndSignal (rts/RtsStartup.c). GHC's hs_exit
  ;;; flushes stdout and stderr through base's flushStdHandles first,
  ;;; unless fast is set. Before the flush the other threads get one
  ;;; turn (exit-turn!). Around both, the +RTS -s report: a snapshot
  ;;; before, the report after (GHC's stat_startExit and
  ;;; stat_exitReport). The timer goes off right after the flush (and
  ;;; before the exit when fast is set), so no other thread runs after
  ;;; it, as in GHC: threads still alive are dropped (GHC's exitTimer
  ;;; and exitScheduler).

  ;; Runs base's flushStdHandles, found by name (D234 (7)), if it is
  ;; bound. A Haskell exception from it is dropped, as GHC drops
  ;; rts_evalIO's result: our catch# frame takes it, not one under
  ;; us. A Chez error or a panic goes through.
  (define (flush-std-handles!)
    (when (top-level-bound? flush-std-handles-name)
      (prim:catch^ (top-level-value flush-std-handles-name) (lambda (e s) (void)))
      (void)))

  ;; What exit runs after the flush: the C finalizers. hs-main sets
  ;; it to (vhc runtime gc)'s run-exit-c-finalizers! (gc imports this
  ;; library, so it can't be imported here). A no-op until then.
  ;; It is a lambda, not a (define (f) ...): set-exit-c-finalizers!
  ;; sets it.
  (define no-exit-c-finalizers (lambda () (void)))
  (define exit-c-finalizers no-exit-c-finalizers)

  ;; Sets what exit runs after the flush (see above).
  (define (set-exit-c-finalizers! proc)
    (set! exit-c-finalizers proc))

  ;; Unless fast: the other threads' turn, the flush, the C
  ;; finalizers (GHC's hs_exit_ runs runAllCFinalizers there), with
  ;; the -s report around them. Fast: none of it.
  (define (exit-flush! fast)
    (when (= fast 0)
      (stats-exit-start!)
      (exit-turn!)
      (flush-std-handles!)
      (set-timer 0)
      (exit-c-finalizers)
      (stats-report!)))

  ;; GHC's hs_exit runs the flush in a new thread at the back of the
  ;; run queue (rts_evalIO), so each runnable thread runs until it
  ;; yields, blocks or ends before the flush. Here the current thread
  ;; yields once, when another thread is runnable.
  (define (exit-turn!)
    (when (and (current-thread) (> (run-queue-length) 0))
      (prim:yield^)))

  ;; shutdownHaskellAndExit: flush unless fast, then exit with code.
  (define (rts:shutdownHaskellAndExit code fast)
    (exit-flush! fast)
    (set-timer 0)
    (exit code))

  ;; exit-flush!'s work without the other threads' turn and the
  ;; flush, then exit with code: the C finalizers and the -s report.
  ;; After a blocked exit-flush!, stats-exit-start! runs again: the
  ;; EXIT time starts over here.
  (define (exit-without-flush! code)
    (stats-exit-start!)
    (set-timer 0)
    (exit-c-finalizers)
    (stats-report!)
    (exit code))

  ;; Has the deadlock exit started? See no-threads-exit!.
  (define no-threads-exiting? #f)

  ;; The give-up of sched's deadlock loop (D297, Note [Deadlock] in
  ;; (vhc runtime sched)): nothing can run and there is no signal to
  ;; wait for. Queues a thread that does what base's topHandler does
  ;; for an uncaught exception: flush, then
  ;; "PROG: no threads to run: infinite loop or deadlock?", then exit
  ;; 1. A second call means that flush blocked (a Handle's MVar held
  ;; by a blocked thread): the message, then the exit with no flush
  ;; (the C finalizers and the -s report still run), exit 1. GHC
  ;; 9.14.1 segfaults here instead (D297). Count 1, no current
  ;; thread.
  (define (no-threads-exit!)
    (cond
      [no-threads-exiting?
       (error-belch! no-threads-message)
       (exit-without-flush! 1)]
      [else
       (set! no-threads-exiting? #t)
       (spawn-thread! (lambda (s)
                        (flush-std-handles!)
                        (error-belch! no-threads-message)
                        (rts:shutdownHaskellAndExit 1 0)))
       (void)]))

  ;; For the tests (tests/run.ss, after each file): exit's C
  ;; finalizers back to the no-op, the deadlock exit not started.
  (define (reset-exit-for-tests!)
    (set! exit-c-finalizers no-exit-c-finalizers)
    (set! no-threads-exiting? #f))

  ;; For the tests: (exit-hook-set? deadlock-exit-started?).
  (define (exit-state)
    (list (not (eq? exit-c-finalizers no-exit-c-finalizers)) no-threads-exiting?))

  ;; The deadlock exit's message. GHC's (the Deadlock exception's
  ;; text) has two spaces after the colon. We print one, the text the
  ;; human chose (D297).
  (define no-threads-message "no threads to run: infinite loop or deadlock?")

  ;; The signals we can't die by, as they stop or continue the
  ;; process.
  (define no-die-signals (list sigstop sigtstp sigttin sigttou sigcont))

  ;; shutdownHaskellAndSignal: flush unless fast, then die by signal
  ;; sig, as GHC's exitBySignal (die-by-signal!). Stop/continue
  ;; signals can't kill us: exit 255. Same if kill returns (the
  ;; default action is ignore). Chez's console port is flushed first:
  ;; kill skips Chez's own exit. The -s file is closed before the
  ;; kill.
  (define (rts:shutdownHaskellAndSignal sig fast)
    (exit-flush! fast)
    (set-timer 0)
    (unless (memv sig no-die-signals)
      (warm-signal-procs!)
      (flush-output-port (console-output-port))
      (die-by-signal! sig))
    (exit 255))

  ;; Dies by signal sig: default action, unblocked, kill ourselves.
  ;; Returns if the default action is ignore (or stop, then
  ;; continue), as the kernel would. No flush and no eval: the signal
  ;; handler calls it in a window (Note [Signals]). The C procedures
  ;; must be warm (warm-signal-procs!).
  (define (die-by-signal! sig)
    (let ([sigset (make-bytevector sizeof-sigset 0)])
      ((c-signal) sig sig-dfl)
      ((c-sigemptyset) sigset)
      ((c-sigaddset) sigset sig)
      ((c-sigprocmask) sig-unblock sigset 0)
      ((c-kill) ((c-getpid)) sig)
      (void)))

  ;;; Signals
  ;;; A port of GHC 9.14.1's rts/posix/Signals.c (non-threaded):
  ;;; stg_sig_install, generic_handler and startSignalHandlers. See
  ;;; Note [Signals]. base's own call is runMainIO's
  ;;; `stg_sig_install SIGINT STG_SIG_RST NULL`.

  #| Note [Signals]

  D296. stg_sig_install sets the OS disposition and the action:
  - HAN and RST: Chez's register-signal-handler with signal-arrived!.
    Chez's C handler (no SA_RESTART, as GHC's) queues the signal, and
    signal-arrived! runs at the next event check, at count 0. That
    may be inside poll-waiters!'s EINTR window or the idle loop's
    window before poll, with no current thread;
  - DFL and IGN: signal(2) with SIG_DFL or SIG_IGN.
  The disposition, the table, GHC's n_haskell_handlers
  (user-handler-count) and reset-signals change in one window, as
  GHC's sig_mutex. So this window makes C calls, against Note [RTS
  state windows]. That is on purpose. signal(2) and sigaction don't
  block. register-signal-handler does its C call in a
  critical-section itself. The C procedures are looked up before the
  window (warm-signal-procs!), so nothing evals inside it.

  signal-arrived! sig does what GHC's startSignalHandlers does for
  one signal, in one window:
  1. RST: GHC's SA_RESETHAND resets at delivery. Here we reset at the
     handler: signal(sig, SIG_DFL). The table keeps RST, as GHC. sig
     goes into reset-signals. If sig was in it already, this is a
     second signal that Chez queued before the reset: GHC would have
     died at delivery, so we die by the signal now (die-by-signal!).
     A new install of sig takes it out of reset-signals.
  2. Unless the action is now DFL (GHC skips only DFL, so IGN still
     starts one) or install-signal-handlers? is #f: calloc a zero
     siginfo_t with only si_signo (offset 0 on Linux and macOS), and
     start a thread with sched's spawn-thread! (mask 0, at the back,
     no switch), labelled "signal handler thread". It runs
     runHandlersPtr p sig. base's ForeignPtr frees p. With no
     runHandlersPtr binding (tools) it frees p and ends.
  With the flag off the signal is dropped. GHC keeps it pending and
  never starts it. The flag can't change at run time, so nobody can
  see the difference.

  One window per signal, not per batch. Chez runs all the queued
  signals of one event check in a row, each at count 0. So no switch
  and no async exception lands inside one signal's work. But the
  timer handler can switch between two signals of one event (the
  enable-interrupts at the end of the window runs it). The rest of
  the batch then runs when the thread comes back. An async exception
  delivered there can drop the rest of the batch. This is rare (a
  probe saw 4 switches in 3000 batches, and no loss). Nothing may run
  at count 0 before signal-arrived!'s disable-interrupts: a probe
  that did lost a third of its signals.

  The run order. GHC's generic_handler interrupts the capability. The
  running thread t returns to the scheduler at its next heap check,
  and goes to the back of the queue (scheduleHandleHeapOverflow).
  Then startSignalHandlers appends the handler thread H. So GHC's
  queue is [others, t, H]. Here the Chez event check queues H at
  once, and t finishes its slice: [others, H, t].

  Differences from GHC (spec §11):
  - the siginfo_t has only si_signo;
  - RST resets at the next safe point, not at delivery;
  - the run order above, and a switch can come inside a batch;
  - two signals handled at one event check start in arrival order
    (GHC: newest first);
  - no "too many pending signals" exit: Chez drops signals past 63
    pending;
  - a failed calloc drops the signal (GHC: out of memory).
  |#

  ;; The action of each signal that has one: signal -> STG_SIG_*.
  ;; A signal not in it has STG_SIG_DFL, as in GHC.
  (define signal-actions (make-eqv-hashtable))

  ;; GHC's n_haskell_handlers: the signals whose action is HAN or
  ;; RST.
  (define user-handler-count 0)

  ;; The RST signals that were reset to SIG_DFL by their handler since
  ;; their last install: signal -> #t.
  (define reset-signals (make-eqv-hashtable))

  ;; GHC's RtsFlags.MiscFlags.install_signal_handlers. Off: no
  ;; handler thread starts. signal-arrived! reads it.
  (define install-handlers? #t)

  ;; Does some signal have a Haskell handler? GHC's anyUserHandlers.
  (define (any-user-handlers?) (> user-handler-count 0))

  ;; Do signals start handler threads? #t by default.
  (define (install-signal-handlers?) install-handlers?)

  ;; Turns the flag above on (#t) or off (#f).
  (define (set-install-signal-handlers! on?)
    (set! install-handlers? on?))

  ;; The C procedures of the signal code. foreign-procedure-for
  ;; caches them, so after warm-signal-procs! they never eval.
  (define (c-signal) (foreign-procedure-for "signal" '(int32 addr) 'addr))
  (define (c-sigemptyset) (foreign-procedure-for "sigemptyset" '(unlifted) 'int32))
  (define (c-sigaddset) (foreign-procedure-for "sigaddset" '(unlifted int32) 'int32))
  (define (c-sigprocmask)
    (foreign-procedure-for "sigprocmask" '(int32 unlifted addr) 'int32))
  (define (c-getpid) (foreign-procedure-for "getpid" '() 'int32))
  (define (c-kill) (foreign-procedure-for "kill" '(int32 int32) 'int32))
  (define (c-calloc) (foreign-procedure-for "calloc" '(word64 word64) 'addr))
  (define (c-free) (foreign-procedure-for "free" '(addr) 'void))

  ;; Looks up every C procedure above once.
  (define (warm-signal-procs!)
    (c-signal) (c-sigemptyset) (c-sigaddset) (c-sigprocmask) (c-getpid) (c-kill)
    (c-calloc) (c-free)
    (void))

  ;; stg_sig_install: sets sig's disposition and action to spi and
  ;; returns the old action. A sig that sigaddset refuses (< 1,
  ;; glibc's 32 and 33, > 64) gives STG_SIG_ERR, as GHC's check. So do
  ;; SIGKILL and SIGSTOP: GHC's sigaction fails on them. Then a bad
  ;; spi is a panic: GHC barfs. mask is ignored. See Note [Signals].
  (define (rts:stg_sig_install sig spi mask)
    (cond
      ;; sig < 0 first, as GHC: sigaddset also refuses it.
      [(or (< sig 0) (not (valid-signal? sig))) stg-sig-err]
      [(or (= sig sigkill) (= sig sigstop)) stg-sig-err]
      [else
       (unless (memv spi (list stg-sig-dfl stg-sig-ign stg-sig-han stg-sig-rst))
         (raise-haskell-panic "stg_sig_install: bad spi"))
       (warm-signal-procs!)
       ;; The checks are above: GHC blocks the signals here.
       (disable-interrupts)
       (let ([old (hashtable-ref signal-actions sig stg-sig-dfl)])
         (cond
           [(handler-action? spi) (register-signal-handler sig signal-arrived!)]
           [(= spi stg-sig-ign) ((c-signal) sig sig-ign)]
           [else ((c-signal) sig sig-dfl)])
         (hashtable-set! signal-actions sig spi)
         (cond
           [(and (handler-action? spi) (not (handler-action? old)))
            (set! user-handler-count (+ user-handler-count 1))]
           [(and (handler-action? old) (not (handler-action? spi)))
            (set! user-handler-count (- user-handler-count 1))]
           [else (void)])
         (hashtable-delete! reset-signals sig)
         (enable-interrupts)
         old)]))

  ;; HAN or RST: a Haskell handler.
  (define (handler-action? spi)
    (or (= spi stg-sig-han) (= spi stg-sig-rst)))

  ;; True if libc takes sig in a sigset_t.
  (define (valid-signal? sig)
    (let ([set (make-bytevector sizeof-sigset 0)])
      (and (= ((c-sigemptyset) set) 0)
           (= ((c-sigaddset) set sig) 0))))

  ;; The Scheme handler of the HAN and RST signals. Count 0, maybe no
  ;; current thread. Never raises. See Note [Signals].
  ;; Nothing may run before the disable-interrupts: at count 0 the
  ;; timer can switch, and the rest of the batch waits or is lost.
  (define (signal-arrived! sig)
    (disable-interrupts)
    (let ([action (hashtable-ref signal-actions sig stg-sig-dfl)])
      (cond
        [(and (= action stg-sig-rst) (hashtable-contains? reset-signals sig))
         (die-by-signal! sig)]
        [else
         (when (= action stg-sig-rst)
           (hashtable-set! reset-signals sig #t)
           ((c-signal) sig sig-dfl))
         (when (and install-handlers? (not (= action stg-sig-dfl)))
           (start-handler-thread! sig))]))
    (enable-interrupts))

  ;; Queues a thread that runs runHandlersPtr p sig. A failed calloc
  ;; drops the signal (GHC: out of memory). Interrupts off.
  (define (start-handler-thread! sig)
    (let ([p ((c-calloc) 1 sizeof-siginfo)])
      (unless (= p 0)
        ;; si_signo
        (foreign-set! 'int p 0 sig)
        (let ([t (spawn-thread! (lambda (s) (run-handlers! p sig) 0))])
          (thread-label-set! t (string->utf8 "signal handler thread"))))))

  ;; The body of a handler thread: base's runHandlersPtr, looked up
  ;; here, not in the handler. With no binding (tools) it frees p.
  (define (run-handlers! p sig)
    (if (top-level-bound? run-handlers-ptr-name)
        (apply3 (whnf (top-level-value run-handlers-ptr-name)) p sig 0)
        ((c-free) p)))

  ;; Test only: sets every signal with an action back to SIG_DFL, then
  ;; forgets the actions, the count and the resets, and turns the
  ;; flag back on.
  (define (reset-signals-for-tests!)
    (warm-signal-procs!)
    (vector-for-each (lambda (sig) ((c-signal) sig sig-dfl))
                     (hashtable-keys signal-actions))
    (hashtable-clear! signal-actions)
    (set! user-handler-count 0)
    (hashtable-clear! reset-signals)
    (set! install-handlers? #t))

  ;; GHC's initDefaultHandlers, two parts. SIGPIPE: a handler that
  ;; does nothing. A write to a closed pipe then returns EPIPE and
  ;; doesn't kill us. Chez boots with SIGPIPE ignored, which does the
  ;; same, but SIG_IGN survives exec: a program we start would get it.
  ;; A handler is reset on exec, so the child gets the default, as
  ;; with GHC. SIGINT: SIG_DFL, in place of Chez's keyboard handler
  ;; (exit 255). So a SIGINT before runMainIO installs its RST kills
  ;; us by the signal (D268, D296; GHC's shutdown_handler exits 252
  ;; there). GHC's SIGQUIT and SIGTSTP handlers are not ported: Chez
  ;; keeps its SIGQUIT exit, and SIGTSTP is the default. Not run at
  ;; load: hs-main ((vhc runtime entry)) calls it at program start,
  ;; as hs_init. Safe to call twice.
  (define (install-default-signal-handlers!)
    (register-signal-handler sigpipe (lambda (sig) (void)))
    ((c-signal) const-sigint sig-dfl)
    (void))

  ;; GHC's resetDefaultHandlers, for --install-signal-handlers=no:
  ;; SIGINT and SIGPIPE to SIG_DFL. GHC leaves them as they were at
  ;; exec, but Chez changed both at boot (SIGINT caught, SIGPIPE
  ;; ignored), so we set them (D297).
  (define (reset-default-signal-handlers!)
    ((c-signal) const-sigint sig-dfl)
    ((c-signal) sigpipe sig-dfl)
    (void))

  ;; hs_init_ghc's part: the defaults when install-signal-handlers? is
  ;; on, else SIGINT and SIGPIPE to SIG_DFL. hs-main calls it after
  ;; the RTS args.
  (define (init-signal-handlers!)
    (if install-handlers?
        (install-default-signal-handlers!)
        (reset-default-signal-handlers!)))

  ;;; File locks
  ;;; GHC's rts/FileLock.c: base locks a file on open, as Haskell
  ;;; 2010 wants (many readers or one writer per file), and unlocks on
  ;;; every close. Two tables:
  ;;; - locks: (dev . ino) -> its lock. readers: the reader count, or
  ;;;   -1 for a writer;
  ;;; - lock-ids: id (the fd) -> its locks, newest first. GHC's hash
  ;;;   table keeps duplicate keys and finds the newest first; the
  ;;;   list does the same.

  (define-record-type file-lock
    (fields key (mutable readers))
    (sealed #t))

  (define locks (make-hashtable equal-hash equal?))
  (define lock-ids (make-eqv-hashtable))

  ;; lockFile: 0 if id got the lock on (dev, ino), -1 if the file is
  ;; locked against it. for-writing is a C int: non-zero is a writer.
  ;; The lookup and the update are one window, as GHC's
  ;; file_lock_mutex: else two writers could both get the lock.
  (define (rts:lockFile id dev ino for-writing)
    (let ([key (cons dev ino)]
          [writer? (not (= for-writing 0))])
      (disable-interrupts)
      (let* ([lock (hashtable-ref locks key #f)]
             [r (cond
                  [(not lock)
                   (let ([new (make-file-lock key (if writer? -1 1))])
                     (hashtable-set! locks key new)
                     (push-lock! id new)
                     0)]
                  [(or writer? (< (file-lock-readers lock) 0)) -1]
                  [else
                   (push-lock! id lock)
                   (file-lock-readers-set! lock (+ (file-lock-readers lock) 1))
                   0])])
        (enable-interrupts)
        r)))

  (define (push-lock! id lock)
    (hashtable-update! lock-ids id (lambda (ls) (cons lock ls)) '()))

  ;; unlockFile: drops id's newest lock and returns 0, or 1 if id has
  ;; none. base calls it on every close, so 1 is normal. One window,
  ;; as lockFile.
  (define (rts:unlockFile id)
    (disable-interrupts)
    (let* ([ls (hashtable-ref lock-ids id '())]
           [r (if (null? ls)
                  1
                  (let* ([lock (car ls)]
                         [n (file-lock-readers lock)]
                         [n2 (if (< n 0) (+ n 1) (- n 1))])
                    (file-lock-readers-set! lock n2)
                    (when (= n2 0)
                      (hashtable-delete! locks (file-lock-key lock)))
                    (if (null? (cdr ls))
                        (hashtable-delete! lock-ids id)
                        (hashtable-set! lock-ids id (cdr ls)))
                    0))])
      (enable-interrupts)
      r))

  ;; Test only: drops every lock.
  (define (reset-locks-for-tests!)
    (hashtable-clear! locks)
    (hashtable-clear! lock-ids))

  ;;; Arenas
  ;;; GHC's rts/Arena.c, for base's Foreign.Marshal.Pool. An arena
  ;;; hands out memory from blocks and frees them all at once. The
  ;;; handle (GHC's Arena*) is a number from a counter: non-zero and
  ;;; never used twice. base only passes it back, never reads through
  ;;; it. So a freed or unknown handle is always a Chez error (GHC:
  ;;; undefined). arenas maps it to its state. A block is a
  ;;; foreign-alloc of n * 4096 bytes (GHC's BLOCK_SIZE); malloc aligns
  ;;; it to 16. The memory is not zeroed, as in GHC.

  ;; blocks: every block's address; next: the next free byte; lim:
  ;; the end of the current block.
  (define-record-type arena
    (fields (mutable blocks) (mutable next) (mutable lim))
    (sealed #t))

  (define arenas (make-eqv-hashtable))

  ;; The last handle given out.
  (define last-arena-id 0)

  (define block-size 4096)

  ;; GHC -threaded has no lock here. We keep the non-threaded RTS's
  ;; atomicity: each entry reads and writes the state in a window, and
  ;; foreign-alloc, foreign-free and the errors run outside it.

  ;; newArena: a new arena with one block, as GHC.
  (define (rts:newArena)
    (let ([block (foreign-alloc block-size)])
      (disable-interrupts)
      (let ([id (+ last-arena-id 1)])
        (set! last-arena-id id)
        (hashtable-set! arenas id
                        (make-arena (list block) block (+ block block-size)))
        (enable-interrupts)
        id)))

  ;; The error for a handle that is not in arenas.
  (define (no-arena who handle)
    (error who "not a live arena" handle))

  ;; arenaAlloc: size bytes, rounded up to 8 (GHC's MIN_ALIGN), so
  ;; the address is 8-aligned. The current block if it fits (GHC's
  ;; strict <), else a new one of enough blocks; the old block's tail
  ;; is wasted, as in GHC. The new block is allocated between two
  ;; windows. An arenaFree of the same arena in between is misuse
  ;; (undefined in GHC too): the block then leaks onto the dead
  ;; record.
  (define (rts:arenaAlloc handle size)
    (let ([n (* 8 (quotient (+ size 7) 8))])
      (disable-interrupts)
      (let ([a (hashtable-ref arenas handle #f)])
        (cond
          [(not a)
           (enable-interrupts)
           (no-arena 'arenaAlloc handle)]
          [(< (+ (arena-next a) n) (arena-lim a))
           (let ([p (arena-next a)])
             (arena-next-set! a (+ p n))
             (enable-interrupts)
             p)]
          [else
           (enable-interrupts)
           (let* ([len (* block-size
                          (max 1 (quotient (+ n block-size -1) block-size)))]
                  [block (foreign-alloc len)])
             (disable-interrupts)
             (arena-blocks-set! a (cons block (arena-blocks a)))
             (arena-next-set! a (+ block n))
             (arena-lim-set! a (+ block len))
             (enable-interrupts)
             block)]))))

  ;; arenaFree: frees every block.
  (define (rts:arenaFree handle)
    (disable-interrupts)
    (let* ([a (hashtable-ref arenas handle #f)]
           [blocks (if a (arena-blocks a) '())])
      (when a (hashtable-delete! arenas handle))
      (enable-interrupts)
      (unless a (no-arena 'arenaFree handle))
      (for-each foreign-free blocks)))

  ;;; Wrappers

  ;; freeHaskellFunctionPtr: frees a "wrapper" import's FunPtr. There
  ;; are none before M4, so any call is a Chez error. base never calls
  ;; it; only user code can.
  (define (rts:freeHaskellFunctionPtr addr)
    (error 'freeHaskellFunctionPtr "no \"wrapper\" imports before M4" addr))

  ;;; Data entries
  ;;; RTS globals that base reads through a label literal (&S,
  ;;; Note [Label literals] in (vhc runtime ffi)): pinned bytevectors,
  ;;; so the address never moves. Library variables, so they live as
  ;;; long as the runtime.

  ;; RtsFlags: GHC's RTS_FLAGS (rts/include/rts/Flags.h), all zeros.
  ;; base reads TraceFlags.user (Debug.Trace) and, through getRTSFlags,
  ;; the rest. Zero is a valid value for every field (enums at 0, NULL
  ;; strings), but not GHC's defaults (D242 (3)). The size on x86_64,
  ;; as (offset, size): GcFlags (0, 192), ConcFlags (192, 16),
  ;; MiscFlags (208, 40), DebugFlags (248, 22 + 2 pad), CcFlags (272,
  ;; 24), ProfFlags (296, 96), TraceFlags (392, 48), TickyFlags (440,
  ;; 16), ParFlags (456, 40), HpcFlags (496, 8): 504. Fixed for GHC
  ;; 9.14.1 on x86_64: a GHC upgrade checks it again.
  (define rts:RtsFlags (make-pinned-bytevector 504 0))

  ;; enabled_capabilities: a uint32_t (rts/Capability.c), 1. base's
  ;; getNumCapabilities reads it. setNumCapabilities never changes it.
  (define rts:enabled_capabilities
    (let ([bv (make-pinned-bytevector 4 0)])
      (bytevector-u32-native-set! bv 0 1)
      bv)))
