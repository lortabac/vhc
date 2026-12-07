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
;;;   allocation-limit flags, the IO manager fds, the argv images and
;;;   their source) and a top-level mutable vector (the five stores).
;;;   They are the RTS's own globals. M12 needs a lock on them;
;;; - unset values: the fds start at -1, the main Weak# and the argv
;;;   images at #f, as in the C RTS;
;;; - reset-stores-for-tests!, reset-argv-for-tests! and
;;;   cmdline->argv, exports only the tests use;
;;; - guard, in read-cmdline: no /proc means the fallback;
;;; - hard-coded x86_64 Linux constants (signal numbers, SIG_UNBLOCK,
;;;   the sigset_t size). T02's item 26 table replaces them;
;;; - the RTS_FLAGS size, fixed for GHC 9.14.1 on x86_64: it changes
;;;   only with the pinned GHC;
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
    rts:getMonotonicNSec rts:performGC rts:performMajorGC rts:performBlockingMajorGC
    rts:getRTSStats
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
    set-program-arguments! cmdline->argv reset-argv-for-tests!
    ;; Messages
    rts:reportStackOverflow rts:reportHeapOverflow rts:setNumCapabilities
    ;; Exit
    flush-std-handles! rts:shutdownHaskellAndExit rts:shutdownHaskellAndSignal
    ;; Data entries
    rts:RtsFlags rts:enabled_capabilities)
  (import (chezscheme)
          (only (vhc runtime prims) make-pinned-bytevector pinned-bytevector-address)
          (only (vhc runtime exception) flush-std-handles-name)
          (only (vhc runtime control) prim:catch^)
          (only (vhc runtime ffi) foreign-procedure-for c-string->bytevector))

  ;;; Constants
  ;;; No bound threads, not threaded, no stats (no +RTS -T), one
  ;;; processor (rts/posix/OSThreads.c without THREADED_RTS).

  (define (rts:rtsSupportsBoundThreads) 0)

  (define (rts:rts_isThreaded) 0)

  (define (rts:getRTSStatsEnabled) 0)

  (define (rts:getNumberOfProcessors) 1)

  ;;; Threads

  ;; The main thread's Weak#, from rts_setMainThread (GHC's
  ;; topHandlerPtr, rts/TopHandler.c). M4's deadlock check reads it.
  (define main-thread-weak #f)

  ;; rts_setMainThread: keeps w, an unlifted Weak#.
  (define (rts:rts_setMainThread w)
    (set! main-thread-weak w))

  ;; GHC's two allocation-limit flags (rts/sm/GC.c). Nothing reads
  ;; them: there is no allocation limit.
  (define alloc-limit-kill 0)
  (define alloc-limit-kill-in-ffi 0)

  ;; setAllocLimitKill: keeps the two bool args (word8 0 or 1).
  (define (rts:setAllocLimitKill kill kill-in-ffi)
    (set! alloc-limit-kill kill)
    (set! alloc-limit-kill-in-ffi kill-in-ffi))

  ;; forkOS_createThread: -1, as GHC's non-threaded RTS. base never
  ;; calls it: forkOS checks rtsSupportsBoundThreads first.
  (define (rts:forkOS_createThread sp) -1)

  ;;; Clock and GC

  ;; getMonotonicNSec: the monotonic clock in ns (GHC's
  ;; CLOCK_MONOTONIC). The same clock as delay#.
  (define (rts:getMonotonicNSec)
    (let ([t (current-time 'time-monotonic)])
      (+ (* (time-second t) 1000000000) (time-nanosecond t))))

  ;; The GC entries call collect directly. M4: route them through the
  ;; collect-request-handler's poll of dead weaks (take-dead-weaks! in
  ;; (vhc runtime weak)), so finalizers get scheduled as after GHC's
  ;; performGC.

  ;; performGC: a minor collection.
  (define (rts:performGC)
    (collect 0))

  ;; performMajorGC, performBlockingMajorGC: a full collection.
  (define (rts:performMajorGC)
    (collect (collect-maximum-generation)))

  (define (rts:performBlockingMajorGC)
    (collect (collect-maximum-generation)))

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

  ;; The value of slot i: ptr if it was empty.
  (define (get-or-set! i ptr)
    (when (= (vector-ref stores i) 0)
      (vector-set! stores i ptr))
    (vector-ref stores i))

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
  ;;; full-image, which never changes (getFullProgArgv). M3 parses no
  ;;; +RTS options, so both start with the same args.
  ;;;
  ;;; They are built at the first use, from argv-source if
  ;;; set-program-arguments! gave one, else from the process
  ;;; (default-argv).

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

  ;; Builds the two images if they are not there yet. Lazy init: the
  ;; callers that only read (prog-name) keep their names without !.
  (define (ensure-images!)
    (unless prog-image
      (let ([args (or argv-source (default-argv))])
        (set! prog-image (bytes->image args))
        (set! full-image (bytes->image args)))))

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
  ;; program with its own args (vhc-run --main). strings are encoded
  ;; as UTF-8. Raises once the images are built: call it first.
  (define (set-program-arguments! strings)
    (when prog-image
      (error 'set-program-arguments! "too late: argv is in use"))
    (set! argv-source (map string->utf8 strings)))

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
      (set! prog-image (bytes->image args))))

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

  ;;; Messages
  ;;; GHC's errorBelch: `<prog-name>: <msg>\n` on stderr
  ;;; (rts/RtsMessages.c rtsErrorMsgFn). It goes through write(2):
  ;;; no buffer, so it lands in order with base's own fd 2 writes.

  ;; Writes `<prog-name>: msg\n` to fd 2. msg is a string, written as
  ;; UTF-8.
  (define (error-belch! msg)
    (let ([bv (call-with-bytevector-output-port
               (lambda (p)
                 (put-bytevector p (prog-name))
                 (put-bytevector p (string->utf8 ": "))
                 (put-bytevector p (string->utf8 msg))
                 (put-u8 p (char->integer #\newline))))]
          [c-write (foreign-procedure-for "write" '(int32 unlifted word64) 'int64)])
      ;; write may take only part: write the rest. Stop on an error.
      (let loop ([bv bv])
        (let ([n (c-write 2 bv (bytevector-length bv))])
          (when (and (> n 0) (< n (bytevector-length bv)))
            (loop (sub-bytevector bv n (bytevector-length bv))))))))

  ;; reportStackOverflow: GHC's StackOverflowHook text for
  ;; -rtsopts=some (rts/hooks/StackOverflow.c). The size is 0: M3 has
  ;; no stack size, and only a user throw gets here. t is the thread.
  (define (rts:reportStackOverflow t)
    (error-belch! "Stack space overflow: current size 0 bytes.")
    (error-belch! "Relink with -rtsopts and use `+RTS -Ksize -RTS' to increase it."))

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
  ;;; unless fast is set. M3 has nothing else to shut down.

  ;; Runs base's flushStdHandles, found by name (D234 (7)), if it is
  ;; bound. A Haskell exception from it is dropped, as GHC drops
  ;; rts_evalIO's result: our catch# frame takes it, not one under
  ;; us. A Chez error or a panic goes through.
  (define (flush-std-handles!)
    (when (top-level-bound? flush-std-handles-name)
      (prim:catch^ (top-level-value flush-std-handles-name) (lambda (e s) (void)))
      (void)))

  ;; shutdownHaskellAndExit: flush unless fast, then exit with code.
  (define (rts:shutdownHaskellAndExit code fast)
    (when (= fast 0)
      (flush-std-handles!))
    (exit code))

  ;; x86_64 Linux constants. T02's item 26 table replaces them.
  ;; The signals we can't die by, as they stop or continue the
  ;; process: SIGSTOP, SIGTSTP, SIGTTIN, SIGTTOU, SIGCONT.
  (define no-die-signals '(19 20 21 22 18))
  (define sig-dfl 0)
  (define sig-unblock 1)
  (define sigset-size 128)

  ;; shutdownHaskellAndSignal: flush unless fast, then die by signal
  ;; sig, as GHC's exitBySignal: default action, unblocked, kill
  ;; ourselves. Stop/continue signals can't kill us: exit 255. Same
  ;; if kill returns (the default action is ignore). Chez's console
  ;; port is flushed first: kill skips Chez's own exit.
  (define (rts:shutdownHaskellAndSignal sig fast)
    (when (= fast 0)
      (flush-std-handles!))
    (unless (memv sig no-die-signals)
      (let ([sigset (make-bytevector sigset-size 0)]
            [c-signal (foreign-procedure-for "signal" '(int32 addr) 'addr)]
            [c-sigemptyset (foreign-procedure-for "sigemptyset" '(unlifted) 'int32)]
            [c-sigaddset (foreign-procedure-for "sigaddset" '(unlifted int32) 'int32)]
            [c-sigprocmask
             (foreign-procedure-for "sigprocmask" '(int32 unlifted addr) 'int32)]
            [c-getpid (foreign-procedure-for "getpid" '() 'int32)]
            [c-kill (foreign-procedure-for "kill" '(int32 int32) 'int32)])
        (c-signal sig sig-dfl)
        (c-sigemptyset sigset)
        (c-sigaddset sigset sig)
        (c-sigprocmask sig-unblock sigset 0)
        (flush-output-port (console-output-port))
        (c-kill (c-getpid) sig)))
    (exit 255))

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
