;;; Tests for (vhc runtime rts). An rt- test: it runs against both
;;; variants. Each entry is called through foreign-call with the reps
;;; of base's ccall, so the rts: dispatch is tested too.
;;;
;;; All tests/unit files share one process. The store slots are
;;; global: the store tests empty them before and after
;;; (reset-stores-for-tests!), so they never see or leave fake
;;; pointers.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime prims)
        (vhc runtime ffi)
        (vhc runtime rts))

;;; Exports

(define exports (environment-symbols (environment '(vhc runtime rts))))

(check-equal! "exports"
              (sort-symbols
               '(rts:rtsSupportsBoundThreads rts:rts_isThreaded rts:getRTSStatsEnabled
                 rts:getNumberOfProcessors
                 rts:rts_setMainThread rts:setAllocLimitKill rts:forkOS_createThread
                 rts:getMonotonicNSec rts:performGC rts:performMajorGC
                 rts:performBlockingMajorGC rts:getRTSStats
                 rts:getOrSetGHCConcSignalSignalHandlerStore
                 rts:getOrSetSystemEventThreadEventManagerStore
                 rts:getOrSetSystemEventThreadIOManagerThreadStore
                 rts:getOrSetSystemTimerThreadEventManagerStore
                 rts:getOrSetSystemTimerThreadIOManagerThreadStore
                 reset-stores-for-tests!
                 rts:setIOManagerControlFd rts:setTimerManagerControlFd
                 rts:setIOManagerWakeupFd
                 rts:startProfTimer rts:stopProfTimer rts:startHeapProfTimer
                 rts:stopHeapProfTimer rts:requestHeapCensus
                 rts:requestTickyCounterSamples rts:flushEventLog rts:lookupIPE
                 rts:libdwGetBacktrace rts:libdwLookupLocation rts:libdwPoolTake
                 rts:libdwPoolClear rts:libdwPoolRelease rts:backtraceFree))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

;;; Constants

(check-equal! "rtsSupportsBoundThreads" 0
              ((foreign-call "rtsSupportsBoundThreads" '() 'int)))
(check-equal! "rts_isThreaded" 0 ((foreign-call "rts_isThreaded" '() 'int)))
(check-equal! "getNumberOfProcessors" 1
              ((foreign-call "getNumberOfProcessors" '() 'word32)))
(check-equal! "getRTSStatsEnabled" 0 ((foreign-call "getRTSStatsEnabled" '() 'int)))

;;; Threads

(check-equal! "rts_setMainThread: one value" 1
              (length (vals (lambda ()
                              ((foreign-call "rts_setMainThread" '(unlifted) 'void)
                               (make-bytevector 1))))))
(check-equal! "setAllocLimitKill: one value" 1
              (length (vals (lambda ()
                              ((foreign-call "setAllocLimitKill" '(word8 word8) 'void)
                               1 0)))))
(check-equal! "forkOS_createThread: -1" -1
              ((foreign-call "forkOS_createThread" '(addr) 'int32) 0))

;;; Clock

(define monotonic-ns (foreign-call "getMonotonicNSec" '() 'word64))

(let* ([a (monotonic-ns)] [b (monotonic-ns)])
  (check! "getMonotonicNSec: an exact integer" (and (integer? a) (exact? a) (> a 0)))
  (check! "getMonotonicNSec: never goes back" (<= a b)))

;; Sleeps until 1 ms has passed on the monotonic clock. sleep can end
;; early on a signal, so it loops to the deadline, as delay# does.
(define (sleep-1ms!)
  (let ([end (add-duration (current-time 'time-monotonic)
                           (make-time 'time-duration 1000000 0))])
    (let loop ()
      (let ([now (current-time 'time-monotonic)])
        (when (time<? now end)
          (sleep (time-difference end now))
          (loop))))))

(let ([a (monotonic-ns)])
  (sleep-1ms!)
  (check! "getMonotonicNSec: 1 ms later" (>= (- (monotonic-ns) a) 1000000)))

;;; GC

(for-each
 (lambda (name)
   (let ([n (collections)])
     (check-equal! (string-append name ": one value") 1
                   (length (vals (lambda () ((foreign-call name '() 'void))))))
     (check! (string-append name ": collects") (> (collections) n))))
 '("performGC" "performMajorGC" "performBlockingMajorGC"))

;; Minor or major: an object in the oldest generation, held only by a
;; weak pair, survives a minor collection and dies in a major one.
;; The box holds it while a full collection moves it there.
(define holder (box #f))

;; A weak pair to a fresh object in the oldest generation, which
;; nothing else holds.
(define (old-weak!)
  (set-box! holder (make-string 10 #\a))
  (let ([w (weak-cons (unbox holder) '())])
    (collect (collect-maximum-generation))
    (set-box! holder #f)
    w))

(let ([w (old-weak!)])
  ((foreign-call "performGC" '() 'void))
  (check! "performGC: minor, an old object stays" (not (bwp-object? (car w))))
  ((foreign-call "performMajorGC" '() 'void))
  (check! "performMajorGC: major, the old object is gone" (bwp-object? (car w))))
(let ([w (old-weak!)])
  ((foreign-call "performBlockingMajorGC" '() 'void))
  (check! "performBlockingMajorGC: major, the old object is gone" (bwp-object? (car w))))

;;; getRTSStats

;; 376 bytes of RTSStats, then 8 that must stay as they were.
(let* ([buf (make-pinned-bytevector 384 255)]
       [addr (pinned-bytevector-address buf)])
  (check-equal! "getRTSStats: one value" 1
                (length (vals (lambda ()
                                ((foreign-call "getRTSStats" '(addr) 'void) addr)))))
  (check-equal! "getRTSStats: 376 zero bytes" (make-bytevector 376 0)
                (let ([head (make-bytevector 376)])
                  (bytevector-copy! buf 0 head 0 376)
                  head))
  (check-equal! "getRTSStats: nothing after them" (make-bytevector 8 255)
                (let ([tail (make-bytevector 8)])
                  (bytevector-copy! buf 376 tail 0 8)
                  tail)))

;;; Stores

(define store-names
  '("getOrSetGHCConcSignalSignalHandlerStore"
    "getOrSetSystemEventThreadEventManagerStore"
    "getOrSetSystemEventThreadIOManagerThreadStore"
    "getOrSetSystemTimerThreadEventManagerStore"
    "getOrSetSystemTimerThreadIOManagerThreadStore"))

(define (store name) (foreign-call name '(addr) 'addr))

;; Each slot gets its own pointers, so a shared slot would show.
(reset-stores-for-tests!)
(for-each
 (lambda (name i)
   (let ([f (store name)] [p (* 1000 (+ i 1))])
     (check-equal! (string-append name ": 0 leaves it empty") 0 (f 0))
     (check-equal! (string-append name ": the first set wins") p (f p))
     (check-equal! (string-append name ": a second set gets the first") p (f (+ p 1)))
     (check-equal! (string-append name ": 0 gets the first") p (f 0))))
 store-names (iota 5))
(reset-stores-for-tests!)
(check-equal! "reset-stores-for-tests!: the slots are empty" '(0 0 0 0 0)
              (map (lambda (name) ((store name) 0)) store-names))

;;; IO manager fds and no-ops

(for-each
 (lambda (c)
   (check-equal! (string-append (car c) ": one value") 1
                 (length (vals (cdr c)))))
 (list
  (cons "setIOManagerControlFd"
        (lambda () ((foreign-call "setIOManagerControlFd" '(word32 int32) 'void) 0 5)))
  (cons "setTimerManagerControlFd"
        (lambda () ((foreign-call "setTimerManagerControlFd" '(int32) 'void) 6)))
  (cons "setIOManagerWakeupFd"
        (lambda () ((foreign-call "setIOManagerWakeupFd" '(int32) 'void) 7)))
  (cons "startProfTimer" (lambda () ((foreign-call "startProfTimer" '() 'void))))
  (cons "stopProfTimer" (lambda () ((foreign-call "stopProfTimer" '() 'void))))
  (cons "startHeapProfTimer" (lambda () ((foreign-call "startHeapProfTimer" '() 'void))))
  (cons "stopHeapProfTimer" (lambda () ((foreign-call "stopHeapProfTimer" '() 'void))))
  (cons "requestHeapCensus" (lambda () ((foreign-call "requestHeapCensus" '() 'void))))
  (cons "requestTickyCounterSamples"
        (lambda () ((foreign-call "requestTickyCounterSamples" '() 'void))))
  (cons "flushEventLog" (lambda () ((foreign-call "flushEventLog" '(addr) 'void) 0)))
  (cons "libdwPoolClear" (lambda () ((foreign-call "libdwPoolClear" '() 'void))))
  (cons "libdwPoolRelease"
        (lambda () ((foreign-call "libdwPoolRelease" '(addr) 'void) 0)))
  (cons "backtraceFree" (lambda () ((foreign-call "backtraceFree" '(addr) 'void) 0)))))

;;; IPE and libdw

(check-equal! "lookupIPE: not found" 0
              ((foreign-call "lookupIPE" '(addr addr) 'word8) 8 16))
(check-equal! "libdwGetBacktrace: NULL" 0
              ((foreign-call "libdwGetBacktrace" '(addr) 'addr) 0))
(check-equal! "libdwLookupLocation: 1, GHC's stub" 1
              ((foreign-call "libdwLookupLocation" '(addr addr addr) 'int32) 0 0 0))
(check-equal! "libdwPoolTake: NULL" 0 ((foreign-call "libdwPoolTake" '() 'addr)))
