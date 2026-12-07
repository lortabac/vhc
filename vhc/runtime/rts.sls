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
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - top-level variables that are set! (the main thread's Weak#, the
;;;   allocation-limit flags, the IO manager fds) and a top-level
;;;   mutable vector (the five stores). They are the RTS's own
;;;   globals. M12 needs a lock on them;
;;; - unset values: the fds start at -1 and the main Weak# at #f, as
;;;   in the C RTS;
;;; - reset-stores-for-tests!, an export only the tests use;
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
    rts:libdwPoolRelease rts:backtraceFree)
  (import (chezscheme))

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

  (define (rts:backtraceFree bt) (void)))
