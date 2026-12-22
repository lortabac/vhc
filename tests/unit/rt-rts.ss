;;; Tests for (vhc runtime rts). An rt- test: it runs against both
;;; variants. Each entry is called through foreign-call with the reps
;;; of base's ccall, so the rts: dispatch is tested too.
;;;
;;; All tests/unit files share one process. The store slots are
;;; global: the store tests empty them before and after
;;; (reset-stores-for-tests!), so they never see or leave fake
;;; pointers.
;;;
;;; The signal and lock tables are global too: their tests end with
;;; reset-signals-for-tests! and reset-locks-for-tests!. Each arena
;;; test frees its own arenas.
;;;
;;; argv, the messages on stderr, the exits and SIGPIPE also run in a
;;; child process (run-child): it has its own argv, stderr, signal
;;; dispositions and exit status. The argv tests end with
;;; reset-argv-for-tests!, so a later file can still call
;;; set-program-arguments!.
(import (chezscheme) (tests harness) (tests rt-util)
        (only (tests unit-util) run-capture scheme-command slurp contains? starts-with?)
        (vhc runtime prims)
        (vhc runtime exception)
        (vhc runtime control)
        (vhc runtime ffi)
        (vhc runtime rts)
        (only (vhc runtime sched) alloc-limit-flags))

;;; Exports

(define exports (environment-symbols (environment '(vhc runtime rts))))

(check-equal! "exports"
              (sort-symbols
               '(rts:rtsSupportsBoundThreads rts:rts_isThreaded rts:getRTSStatsEnabled
                 rts:getNumberOfProcessors
                 rts:rts_setMainThread rts:setAllocLimitKill rts:forkOS_createThread
                 rts:getMonotonicNSec rts:getRTSStats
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
                 rts:libdwPoolClear rts:libdwPoolRelease rts:backtraceFree
                 rts:getProgArgv rts:setProgArgv rts:getFullProgArgv
                 set-program-arguments! split-program-arguments! cmdline->argv
                 reset-argv-for-tests! sync-prog-name-to-c!
                 write-stderr-line! error-belch! rts:reportStackOverflow
                 rts:reportHeapOverflow
                 rts:setNumCapabilities
                 physical-memory-bytes
                 flush-std-handles! set-exit-c-finalizers! no-threads-exit!
                 reset-exit-for-tests! exit-state
                 rts:shutdownHaskellAndExit
                 rts:shutdownHaskellAndSignal
                 rts:stg_sig_install install-default-signal-handlers!
                 reset-signals-for-tests! any-user-handlers? install-signal-handlers?
                 set-install-signal-handlers! reset-default-signal-handlers!
                 init-signal-handlers!
                 rts:lockFile rts:unlockFile reset-locks-for-tests!
                 rts:newArena rts:arenaAlloc rts:arenaFree
                 rts:freeHaskellFunctionPtr
                 rts:RtsFlags rts:enabled_capabilities))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

;;; Data entries
;;; RTS_FLAGS is 504 bytes on x86_64: HpcFlags, the last part, is at
;;; 496 and 8 long. All zero.

(check! "RtsFlags: pinned" (pinned-bytevector? rts:RtsFlags))
(check-equal! "RtsFlags: 504 zero bytes" (make-bytevector 504 0) rts:RtsFlags)
(check! "enabled_capabilities: pinned" (pinned-bytevector? rts:enabled_capabilities))
(check-equal! "enabled_capabilities: a uint32_t 1" '(4 1)
              (list (bytevector-length rts:enabled_capabilities)
                    (bytevector-u32-native-ref rts:enabled_capabilities 0)))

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
(check-equal! "setAllocLimitKill: sets sched's flags" '((#f #t) (#t #f))
              (let* ([set (foreign-call "setAllocLimitKill" '(word8 word8) 'void)]
                     [a (begin (set 0 1) (call-with-values alloc-limit-flags list))]
                     [b (begin (set 1 0) (call-with-values alloc-limit-flags list))])
                (list a b)))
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

;;; argv

(define get-prog-argv (foreign-call "getProgArgv" '(addr addr) 'void))
(define get-full-prog-argv (foreign-call "getFullProgArgv" '(addr addr) 'void))
(define set-prog-argv (foreign-call "setProgArgv" '(int32 addr) 'void))

;; Where get writes argc (an int) and argv (a pointer).
(define argc-cell (make-pinned-bytevector 8 0))
(define argv-cell (make-pinned-bytevector 8 0))

;; get's argc and its table's address.
(define (argv-pair get)
  (get (pinned-bytevector-address argc-cell) (pinned-bytevector-address argv-cell))
  (cons (foreign-ref 'int (pinned-bytevector-address argc-cell) 0)
        (foreign-ref 'uptr (pinned-bytevector-address argv-cell) 0)))

;; The args of get as bytevectors. Checks the table's final NULL too.
(define (argv-of get label)
  (let* ([p (argv-pair get)] [argc (car p)] [table (cdr p)])
    (check-equal! (string-append label ": NULL after the args") 0
                  (foreign-ref 'uptr table (* argc 8)))
    (map (lambda (i) (c-string->bytevector (foreign-ref 'uptr table (* i 8))))
         (iota argc))))

(define start-args (map string->utf8 (command-line)))

(check-equal! "getProgArgv: NULL pointers, one value" 1
              (length (vals (lambda () (get-prog-argv 0 0)))))
(check-equal! "getFullProgArgv: NULL pointers, one value" 1
              (length (vals (lambda () (get-full-prog-argv 0 0)))))
(check-equal! "getProgArgv: (command-line)" start-args
              (argv-of get-prog-argv "getProgArgv"))
(check-equal! "getFullProgArgv: (command-line)" start-args
              (argv-of get-full-prog-argv "getFullProgArgv"))
(check! "getProgArgv, getFullProgArgv: two images"
        (not (= (cdr (argv-pair get-prog-argv)) (cdr (argv-pair get-full-prog-argv)))))

(bytevector-fill! argc-cell 255)
(get-prog-argv (pinned-bytevector-address argc-cell) 0)
(check-equal! "getProgArgv: argc only" (length start-args)
              (foreign-ref 'int (pinned-bytevector-address argc-cell) 0))
(check-equal! "getProgArgv: argc is a C int, byte 4 untouched" 255
              (bytevector-u8-ref argc-cell 4))

(check! "set-program-arguments!: raises once argv is in use"
        (chez-error? (lambda () (set-program-arguments! '("x")))))

;; A table of new C strings (literals: the registry keeps them).
(define (c-table strs)
  (let ([table (make-pinned-bytevector (* 8 (+ (length strs) 1)) 0)])
    (for-each
     (lambda (str i)
       (foreign-set! 'uptr (pinned-bytevector-address table) (* i 8)
                     (string-literal-address (make-string-literal (string->utf8 str)))))
     strs (iota (length strs)))
    table))

(let ([table (c-table '("/a/b/prog" "x" "é"))])
  (check-equal! "setProgArgv: one value" 1
                (length (vals (lambda ()
                                (set-prog-argv 3 (pinned-bytevector-address table))))))
  (check-equal! "setProgArgv: getProgArgv sees it"
                (map string->utf8 '("/a/b/prog" "x" "é"))
                (argv-of get-prog-argv "after setProgArgv"))
  (check-equal! "setProgArgv: getFullProgArgv does not" start-args
                (argv-of get-full-prog-argv "full after setProgArgv")))

;; set from the current image's own table: it reads before it
;; replaces, so the args stay.
(set-prog-argv 2 (cdr (argv-pair get-prog-argv)))
(check-equal! "setProgArgv: from its own table" (map string->utf8 '("/a/b/prog" "x"))
              (argv-of get-prog-argv "own table"))
(set-prog-argv 0 0)
(check-equal! "setProgArgv: 0 args" '() (argv-of get-prog-argv "0 args"))

;; Back to the start.
(let ([table (c-table (command-line))])
  (set-prog-argv (length start-args) (pinned-bytevector-address table))
  (check-equal! "setProgArgv: back" start-args (argv-of get-prog-argv "back")))

;; libvhcrts is never loaded in this process, so the push does nothing
;; (setProgArgv above called it too). native-lib.ss tests it with the
;; library, in a child.
(check! "sync-prog-name-to-c!: no libvhcrts here"
        (not (foreign-entry? "vhc_rts_set_prog_name")))
(check-equal! "sync-prog-name-to-c!: without libvhcrts, nothing" 1
              (length (vals sync-prog-name-to-c!)))

;; The source: /proc/self/cmdline's last entries, else (command-line).
(define (bvs . strs) (map string->utf8 strs))

(check-equal! "cmdline->argv: the last entries"
              (bvs "t.ss" "a")
              (cmdline->argv (string->utf8 "scheme\x0;--script\x0;t.ss\x0;a\x0;")
                             '("t.ss" "a")))
(check-equal! "cmdline->argv: raw bytes stay"
              (list (string->utf8 "t.ss") (bytevector 120 255 121))
              (cmdline->argv (bytevector 115 0 116 46 115 115 0 120 255 121 0)
                             '("t.ss" "x\xfffd;y")))
(check-equal! "cmdline->argv: an empty arg" (bvs "t.ss" "" "b")
              (cmdline->argv (string->utf8 "s\x0;t.ss\x0;\x0;b\x0;") '("t.ss" "" "b")))
(check-equal! "cmdline->argv: no final NUL" (bvs "t.ss" "b")
              (cmdline->argv (string->utf8 "s\x0;t.ss\x0;b") '("t.ss" "b")))
(check-equal! "cmdline->argv: no /proc, UTF-8" (bvs "t.ss" "é")
              (cmdline->argv #f '("t.ss" "é")))
(check-equal! "cmdline->argv: too few entries, UTF-8" (bvs "a" "b" "é")
              (cmdline->argv (string->utf8 "b\x0;c\x0;") '("a" "b" "é")))
(check-equal! "cmdline->argv: no args" '() (cmdline->argv (string->utf8 "s\x0;") '()))
(check-equal! "cmdline->argv: an entry that differs, UTF-8" (bvs "a" "c")
              (cmdline->argv (string->utf8 "s\x0;a\x0;b\x0;") '("a" "c")))
;; The REPL's (command-line) is (""): not the real argv.
(check-equal! "cmdline->argv: the REPL, UTF-8" (bvs "")
              (cmdline->argv (string->utf8 "scheme\x0;-q\x0;--libexts\x0;.sls\x0;")
                             '("")))

;;; Signals
;;; STG_SIG_DFL -1, IGN -2, ERR -3, HAN -4, RST -5. The reps are
;;; base's: int stg_sig_install(int, int, void *). stg_sig_install
;;; changes the OS disposition (D296). So in this process it only
;;; changes SIGUSR1 (10), SIGUSR2 (12) and 34 (a real-time signal),
;;; and no signal is sent. The other numbers here give ERR before
;;; any OS call. The rest is in a child, here and in rt-signals.ss.

(define sig-install (foreign-call "stg_sig_install" '(int32 int32 addr) 'int32))

(reset-signals-for-tests!)
(check-equal! "stg_sig_install: the first call gets DFL" -1 (sig-install 10 -5 0))
(reset-signals-for-tests!)
(check-equal! "stg_sig_install: each call gets the old action"
              '(-1 -2 -4 -5 -1)
              (let* ([a (sig-install 10 -2 0)]
                     [b (sig-install 10 -4 0)]
                     [c (sig-install 10 -5 0)]
                     [d (sig-install 10 -1 0)]
                     [e (sig-install 10 -1 0)])
                (list a b c d e)))
(check-equal! "stg_sig_install: two signals are apart" '(-1 -1 -2 -4)
              (let* ([a (sig-install 10 -2 0)]
                     [b (sig-install 12 -4 0)]
                     [c (sig-install 10 -1 0)]
                     [d (sig-install 12 -1 0)])
                (list a b c d)))
;; map has no order, but ERR records nothing, so it doesn't matter.
(check-equal! "stg_sig_install: -1, 0, 32, 33 and 65 give ERR" '(-3 -3 -3 -3 -3)
              (map (lambda (sig) (sig-install sig -2 0)) '(-1 0 32 33 65)))
;; GHC's sigaction refuses SIGKILL and SIGSTOP, whatever the action,
;; so nothing is ever recorded for them.
(check-equal! "stg_sig_install: SIGKILL and SIGSTOP give ERR for IGN and DFL"
              '(-3 -3 -3 -3)
              (let* ([a (sig-install 9 -2 0)]
                     [b (sig-install 19 -2 0)]
                     [c (sig-install 9 -1 0)]
                     [d (sig-install 19 -1 0)])
                (list a b c d)))
(check! "stg_sig_install: a bad spi is a panic, not a Haskell exception"
        (haskell-panic? (raised (lambda () (sig-install 12 7 0)))))
(check-equal! "stg_sig_install: a bad spi records nothing" -1 (sig-install 12 -1 0))
(check-equal! "stg_sig_install: a bad signal comes before a bad spi" -3
              (sig-install 0 7 0))
(check-equal! "stg_sig_install: the mask is ignored" -1 (sig-install 34 -2 12345))
(reset-signals-for-tests!)
(check-equal! "reset-signals-for-tests!: back to DFL" -1 (sig-install 10 -1 0))
(reset-signals-for-tests!)

;; GHC's n_haskell_handlers: HAN and RST count once per signal.
(check! "any-user-handlers?: none at first" (not (any-user-handlers?)))
(sig-install 10 -4 0)
(check! "any-user-handlers?: HAN" (any-user-handlers?))
(sig-install 10 -5 0)
(sig-install 10 -4 0)
(sig-install 10 -1 0)
(check! "any-user-handlers?: HAN, RST, HAN, then DFL: none" (not (any-user-handlers?)))
(sig-install 10 -4 0)
(sig-install 12 -5 0)
(sig-install 10 -2 0)
(check! "any-user-handlers?: one of two left" (any-user-handlers?))
(sig-install 12 -1 0)
(check! "any-user-handlers?: IGN and DFL don't count" (not (any-user-handlers?)))
(sig-install 10 -4 0)
(reset-signals-for-tests!)
(check! "reset-signals-for-tests!: no handler" (not (any-user-handlers?)))

(check! "install-signal-handlers?: on by default" (install-signal-handlers?))
(set-install-signal-handlers! #f)
(check! "set-install-signal-handlers!: off" (not (install-signal-handlers?)))
(reset-signals-for-tests!)
(check! "reset-signals-for-tests!: the flag back on" (install-signal-handlers?))

;;; File locks
;;; base: lockFile(fd, dev, ino, for_writing), unlockFile(fd).

(define lock-file (foreign-call "lockFile" '(word64 word64 word64 int32) 'int32))
(define unlock-file (foreign-call "unlockFile" '(word64) 'int32))

(reset-locks-for-tests!)
(check-equal! "lockFile: two readers, then a writer is refused" '(0 0 -1)
              (let* ([a (lock-file 3 1 100 0)]
                     [b (lock-file 4 1 100 0)]
                     [c (lock-file 5 1 100 1)])
                (list a b c)))
(check-equal! "unlockFile: both readers, then the writer gets it, a reader not"
              '(0 0 0 -1 -1)
              (let* ([a (unlock-file 3)]
                     [b (unlock-file 4)]
                     [c (lock-file 5 1 100 1)]
                     [d (lock-file 6 1 100 0)]
                     [e (lock-file 7 1 100 2)])
                (list a b c d e)))
(check-equal! "lockFile: another inode, another device are apart" '(0 0)
              (let* ([a (lock-file 8 1 101 1)] [b (lock-file 9 2 100 1)])
                (list a b)))
(check-equal! "unlockFile: the writer; then a reader gets the file" '(0 0)
              (let* ([a (unlock-file 5)] [b (lock-file 10 1 100 0)])
                (list a b)))
(check-equal! "unlockFile: an id with no lock gives 1" '(1 1)
              (let* ([a (unlock-file 99)] [b (unlock-file 5)])
                (list a b)))
(let ([big (- (expt 2 64) 1)])
  (check-equal! "lockFile: dev and ino up to 2^64-1" '(0 -1 0 0)
                (let* ([a (lock-file big big big 1)]
                       [b (lock-file 11 big big 0)]
                       [c (unlock-file big)]
                       [d (lock-file 11 big big 0)])
                  (list a b c d))))
;; One id on two files: the newest lock goes first, as GHC's hash
;; table.
(reset-locks-for-tests!)
(check-equal! "unlockFile: the same id twice, newest first" '(0 0 0 -1 0 0 1)
              (let* ([a (lock-file 20 5 1 1)]
                     [b (lock-file 20 5 2 1)]
                     [c (unlock-file 20)]
                     [d (lock-file 21 5 1 1)]
                     [e (lock-file 21 5 2 1)]
                     [f (unlock-file 20)]
                     [g (unlock-file 20)])
                (list a b c d e f g)))
(reset-locks-for-tests!)
(check-equal! "reset-locks-for-tests!: every file is free" 0 (lock-file 21 5 1 1))
(reset-locks-for-tests!)

;;; Arenas

(define new-arena (foreign-call "newArena" '() 'addr))
(define arena-alloc (foreign-call "arenaAlloc" '(addr word64) 'addr))
(define arena-free (foreign-call "arenaFree" '(addr) 'void))

(define (aligned8? p) (= (remainder p 8) 0))

(let* ([a (new-arena)] [b (new-arena)])
  (check! "newArena: not NULL" (and (> a 0) (> b 0)))
  (check! "newArena: two arenas differ" (not (= a b)))
  (arena-free b)
  ;; A handle is never used again: b stays dead after a newArena.
  (let ([c (new-arena)])
    (check! "newArena: a freed handle is not given again" (not (= c b)))
    (check! "arenaAlloc: a freed handle stays a Chez error after a newArena"
            (chez-error? (lambda () (arena-alloc b 8))))
    (arena-free c))
  ;; Each alloc is filled with its own byte. Overlap would show when
  ;; they are read back.
  (let* ([sizes '(1 7 8 0 24)]
         [ps (let loop ([ns sizes] [acc '()])
               (if (null? ns)
                   (reverse acc)
                   (loop (cdr ns) (cons (cons (arena-alloc a (car ns)) (car ns)) acc))))])
    (check! "arenaAlloc: 8-aligned" (for-all (lambda (pn) (aligned8? (car pn))) ps))
    (for-each (lambda (pn i)
                (for-each (lambda (j) (foreign-set! 'unsigned-8 (car pn) j i))
                          (iota (cdr pn))))
              ps (iota (length ps)))
    (check! "arenaAlloc: no overlap"
            (for-all (lambda (pn i)
                       (for-all (lambda (j) (= (foreign-ref 'unsigned-8 (car pn) j) i))
                                (iota (cdr pn))))
                     ps (iota (length ps)))))
  ;; 600 * 8 bytes is more than a 4096-byte block.
  (let ([ps (let loop ([i 0] [acc '()])
              (if (= i 600)
                  (reverse acc)
                  (let ([p (arena-alloc a 8)]) (loop (+ i 1) (cons p acc)))))])
    (for-each (lambda (p i) (foreign-set! 'unsigned-64 p 0 i)) ps (iota 600))
    (check! "arenaAlloc: 600 allocs, 8-aligned, read back"
            (and (for-all aligned8? ps)
                 (for-all (lambda (p i) (= (foreign-ref 'unsigned-64 p 0) i))
                          ps (iota 600))))
    (check! "arenaAlloc: 600 allocs cross a block"
            (exists (lambda (p q) (not (= q (+ p 8))))
                    (reverse (cdr (reverse ps))) (cdr ps))))
  ;; More than a block at once.
  (let ([p (arena-alloc a 10000)])
    (for-each (lambda (j) (foreign-set! 'unsigned-8 p j (remainder j 251))) (iota 10000))
    (check! "arenaAlloc: 10000 bytes, written end to end"
            (and (aligned8? p)
                 (for-all (lambda (j) (= (foreign-ref 'unsigned-8 p j) (remainder j 251)))
                          (iota 10000)))))
  (check-equal! "arenaFree: one value" 1 (length (vals (lambda () (arena-free a)))))
  (check! "arenaAlloc: a freed arena is a Chez error"
          (chez-error? (lambda () (arena-alloc a 8))))
  (check! "arenaFree: a freed arena is a Chez error"
          (chez-error? (lambda () (arena-free a)))))

;;; Wrappers

(let ([c (raised (lambda ()
                   ((foreign-call "freeHaskellFunctionPtr" '(addr) 'void) 4096)))])
  (check! "freeHaskellFunctionPtr: a Chez error, not a Haskell exception"
          (and (error? c) (not (haskell-exception? c))))
  (check! "freeHaskellFunctionPtr: the message names M4"
          (and (message-condition? c) (contains? (condition-message c) "M4"))))

;;; Exit, in this process: exit-handler is parameterized.

;; What thunk passes to exit, or 'returned.
(define (exit-code thunk)
  (call/cc
   (lambda (k)
     (parameterize ([exit-handler (lambda args (k (if (null? args) 'none (car args))))])
       (thunk)
       'returned))))

(define shutdown (foreign-call "shutdownHaskellAndExit" '(int32 int32) 'void))

;; base's flushStdHandles, faked by a Scheme IO action. The real one
;; (if a test before this one loaded base) is put back at the end.
(define saved-flush
  (and (top-level-bound? flush-std-handles-name)
       (top-level-value flush-std-handles-name)))
(define events '())
(define (note! x) (set! events (cons x events)))
(define-top-level-value flush-std-handles-name (lambda (s) (note! 'flush) 0))

(set! events '())
(check-equal! "shutdownHaskellAndExit: the code" 3
              (exit-code (lambda () (note! (shutdown 3 0)))))
(check-equal! "shutdownHaskellAndExit: flush, then exit" '(flush) (reverse events))

(set! events '())
(check-equal! "shutdownHaskellAndExit fast: the code" 4
              (exit-code (lambda () (shutdown 4 1))))
(check-equal! "shutdownHaskellAndExit fast: no flush" '() events)

;; The C finalizers at exit: a hook (gc's, after hs-main sets it) that
;; runs after the flush, on every exit entry, unless fast.
(define shutdown-signal (foreign-call "shutdownHaskellAndSignal" '(int32 int32) 'void))
(set-exit-c-finalizers! (lambda () (note! 'c-finalizers)))

(set! events '())
(exit-code (lambda () (shutdown 3 0)))
(check-equal! "exit hook: after the flush" '(flush c-finalizers) (reverse events))

(set! events '())
(exit-code (lambda () (shutdown 3 1)))
(check-equal! "exit hook: not when fast" '() events)

;; SIGTSTP (20) can't kill us, so the entry ends in (exit 255).
(set! events '())
(check-equal! "exit hook: shutdownHaskellAndSignal exits" 255
              (exit-code (lambda () (shutdown-signal 20 0))))
(check-equal! "exit hook: shutdownHaskellAndSignal runs it after the flush"
              '(flush c-finalizers) (reverse events))

(set! events '())
(exit-code (lambda () (shutdown-signal 20 1)))
(check-equal! "exit hook: shutdownHaskellAndSignal fast: not run" '() events)

(set-exit-c-finalizers! (lambda () (void)))

(set! events '())
(check-equal! "flush-std-handles!: one value" 1 (length (vals flush-std-handles!)))
(check-equal! "flush-std-handles!: flushes" '(flush) events)
(check-clean! "flush-std-handles!")

;; A flush that raises a Haskell exception: our frame takes it, not
;; the catch# under us (topHandler's, in base). exit is not a Haskell
;; exception, so that catch# never sees it: its frame stays, and
;; reset! clears it (the tool rule, docs/runtime.md).
(define-top-level-value flush-std-handles-name
  (lambda (s) (raise-haskell-exception 'boom "boom")))
(let* ([outer? #f]
       [code (exit-code
              (lambda ()
                (prim:catch^ (lambda (s) (shutdown 5 0))
                             (lambda (e s) (set! outer? #t)))))])
  (check-equal! "shutdownHaskellAndExit: a flush that raises still exits" 5 code)
  (check! "shutdownHaskellAndExit: the outer catch# is not entered" (not outer?))
  (reset!))

;; A Chez error in the flush goes through.
(define-top-level-value flush-std-handles-name (lambda (s) (error 'flush "bad")))
(check! "shutdownHaskellAndExit: a Chez error goes through"
        (chez-error? (lambda () (exit-code (lambda () (shutdown 6 0))))))
(reset!)

(define-top-level-value flush-std-handles-name (or saved-flush (lambda (s) 0)))

;;; In a child process: argv from /proc, stderr, exit status.
;;; The script is build/test-rts-child/dir/t.ss, so its prog-name is
;;; t.ss. Its first arg picks what it does.

(define child-dir "build/test-rts-child/dir")
(define child-script (string-append child-dir "/t.ss"))
(define child-status "build/test-rts-child/status")

(system (string-append "rm -rf build/test-rts-child && mkdir -p " child-dir))
(with-output-to-file child-script
  (lambda ()
    (for-each
     write
     '((import (chezscheme) (vhc runtime))
       (define mode (cadr (command-line)))
       (define (call name reps res . args)
         (apply (foreign-call name reps res) args))
       ;; get's args, as lists of bytes.
       (define (args-of name)
         (let ([cell (foreign-alloc 16)])
           (call name '(addr addr) 'void cell (+ cell 8))
           (let ([argc (foreign-ref 'int cell 0)] [table (foreign-ref 'uptr cell 8)])
             (map (lambda (i)
                    (bytevector->u8-list
                     (c-string->bytevector (foreign-ref 'uptr table (* i 8)))))
                  (iota argc)))))
       ;; A C string table of strs.
       (define (c-table strs)
         (let ([table (foreign-alloc (* 8 (+ (length strs) 1)))])
           (for-each
            (lambda (s i)
              (let ([lit (make-string-literal (string->utf8 s))])
                (foreign-set! 'uptr table (* i 8) (string-literal-address lit))))
            strs (iota (length strs)))
           (foreign-set! 'uptr table (* 8 (length strs)) 0)
           table))
       ;; The mask on line name ("SigIgn:") of a /proc status file.
       (define (status-mask name file)
         (let ([p (open-input-file file)] [n (string-length name)])
           (let loop ()
             (let ([l (get-line p)])
               (cond
                 [(eof-object? l) (close-port p) (error 'status-mask "no line" name)]
                 [(and (> (string-length l) n) (string=? (substring l 0 n) name))
                  (close-port p)
                  (string->number (substring l (+ n 1) (string-length l)) 16)]
                 [else (loop)])))))
       (define (masks)
         (list (status-mask "SigIgn:" "/proc/self/status")
               (status-mask "SigCgt:" "/proc/self/status")))
       ;; SIGPIPE is 13: bit 12.
       (define (pipe-bit? mask) (logbit? 12 mask))
       ;; Writes a byte to a pipe whose read end is closed: write's
       ;; result and errno. Then the SIGPIPE bits of us and of an
       ;; exec'd grep.
       (define (pipe-report)
         (let ([fds (make-bytevector 8 0)]
               [c-write (foreign-call "write" '(int32 unlifted word64) 'int64)]
               [c-errno (foreign-call "__errno_location" '() 'addr)])
           ;; Call it once, so its lookup is not between write and
           ;; the errno read.
           (c-errno)
           (call "pipe" '(unlifted) 'int32 fds)
           (call "close" '(int32) 'int32 (bytevector-s32-native-ref fds 0))
           (disable-interrupts)
           (let* ([r (c-write (bytevector-s32-native-ref fds 4) (bytevector 1) 1)]
                  [e (foreign-ref 'int (c-errno) 0)])
             (enable-interrupts)
             (system "grep SigIgn /proc/self/status >build/test-rts-child/grep.txt")
             (list (pipe-bit? (car (masks))) (pipe-bit? (cadr (masks))) r e
                   (pipe-bit? (status-mask "SigIgn:" "build/test-rts-child/grep.txt"))))))
       (define (fake-flush!)
         (define-top-level-value flush-std-handles-name
           (lambda (s) (display "flushed") (flush-output-port) 0)))
       (cond
         [(string=? mode "argv")
          (write (list (args-of "getProgArgv") (args-of "getFullProgArgv")))]
         [(string=? mode "early")
          (set-program-arguments! '("/p/q/né" "z"))
          (write (args-of "getProgArgv"))
          (call "reportHeapOverflow" '() 'void)]
         [(string=? mode "set")
          (call "setProgArgv" '(int32 addr) 'void 2 (c-table '("/a/b/prog" "x")))
          (call "reportHeapOverflow" '() 'void)
          (write (length (args-of "getFullProgArgv")))]
         [(string=? mode "heap") (call "reportHeapOverflow" '() 'void)]
         [(string=? mode "stack")
          (call "reportStackOverflow" '(unlifted) 'void (bytevector))]
         [(string=? mode "caps")
          (call "setNumCapabilities" '(word32) 'void 1)
          (call "setNumCapabilities" '(word32) 'void 4)]
         [(string=? mode "exit-unbound")
          (call "shutdownHaskellAndExit" '(int32 int32) 'void 7 0)]
         [(string=? mode "exit")
          (fake-flush!)
          (call "shutdownHaskellAndExit" '(int32 int32) 'void 3 0)]
         [(string=? mode "signal")
          (fake-flush!)
          (call "shutdownHaskellAndSignal" '(int32 int32) 'void
                (string->number (caddr (command-line)))
                (string->number (cadddr (command-line))))]
         [(string=? mode "signal-stats")
          (fake-flush!)
          (stats-start! (string->utf8 "build/test-rts-child/stats")
                        (string->utf8 "'t.ss' +RTS '-s'\n"))
          (stats-init-done!)
          (call "shutdownHaskellAndSignal" '(int32 int32) 'void 15 0)]
         [(string=? mode "exit-stats-fast")
          (fake-flush!)
          (stats-start! (string->utf8 "build/test-rts-child/stats-fast")
                        (string->utf8 "'t.ss' +RTS '-s'\n"))
          (stats-init-done!)
          (call "shutdownHaskellAndExit" '(int32 int32) 'void 3 1)]
         [(string=? mode "sig-install")
          ;; Ignore SIGINT first. RST then makes it caught, not
          ;; ignored.
          (call "signal" '(int32 addr) 'addr 2 1)
          (let* ([r (call "stg_sig_install" '(int32 int32 addr) 'int32 2 -5 0)]
                 [m (masks)])
            (write (list r (logbit? 1 (car m)) (logbit? 1 (cadr m)))))]
         [(string=? mode "sig-edges")
          ;; 1 and 64 are signals: IGN works on both.
          (let* ([a (call "stg_sig_install" '(int32 int32 addr) 'int32 1 -2 0)]
                 [b (call "stg_sig_install" '(int32 int32 addr) 'int32 64 -2 0)]
                 [m (masks)])
            (write (list a b (logbit? 0 (car m)) (logbit? 63 (car m)))))]
         [(string=? mode "pipe") (write (pipe-report))]
         [(string=? mode "pipe-handler")
          (install-default-signal-handlers!)
          (install-default-signal-handlers!)
          (write (pipe-report))]
         [(string=? mode "stats-wrap")
          ;; The handler installed before stats-start! still runs,
          ;; once per request. A collect request of Chez's own may
          ;; come before the explicit call: count from there.
          (let ([n 0])
            (collect-request-handler (lambda () (set! n (+ n 1)) (collect)))
            (stats-start! #f (string->utf8 ""))
            (let ([before n])
              ((collect-request-handler))
              (write (- n before))))]
         [else (display "bad mode")]))))
  'replace)

;; Runs the child with args (shell words), killed after 60 s (a
;; stopped child would hang the run). The list of its exit status
;; (from the shell: 128 + n for signal n), stdout and stderr.
(define (run-child args)
  (let-values ([(status out err)
                (run-capture (string-append "timeout -s KILL 60 " (scheme-command)
                                            " --script " child-script " " args
                                            "; echo $? >" child-status))])
    (list (string->number (first-line (slurp child-status))) out err)))

;; str up to its first newline.
(define (first-line str)
  (let loop ([i 0])
    (cond
      [(= i (string-length str)) str]
      [(char=? (string-ref str i) #\newline) (substring str 0 i)]
      [else (loop (+ i 1))])))

;; argv[1] is x, 0xFF, y: not UTF-8. base gets the bytes.
(let ([r (run-child "argv \"$(printf 'x\\377y')\" ''")])
  (check-equal! "child argv: the raw bytes, from /proc"
                (let ([args (list (bytevector->u8-list (string->utf8 child-script))
                                  (bytevector->u8-list (string->utf8 "argv"))
                                  '(120 255 121)
                                  '())])
                  (list 0 (list args args) ""))
                (list (car r) (read (open-input-string (cadr r))) (caddr r))))

(check-equal! "child set-program-arguments!: before the first use"
              (list 0 (list (bytevector->u8-list (string->utf8 "/p/q/né")) '(122))
                    "né: Out of memory\n\n")
              (let ([r (run-child "early")])
                (list (car r) (read (open-input-string (cadr r))) (caddr r))))

(check-equal! "child setProgArgv: prog-name is the new basename, full argv stays"
              '(0 "2" "prog: Out of memory\n\n")
              (run-child "set"))

(check-equal! "child reportHeapOverflow" '(0 "" "t.ss: Out of memory\n\n")
              (run-child "heap"))

;; The size is the child's stack now: some bytes, a multiple of 8 (0
;; in the portable variant, which has no walk).
(let* ([r (run-child "stack")]
       [err (caddr r)]
       [head "t.ss: Stack space overflow: current size "]
       [tail (string-append " bytes.\n"
                            "t.ss: Use `+RTS -Ksize -RTS' to increase it.\n")]
       [size (and (starts-with? err head)
                  (> (string-length err) (+ (string-length head) (string-length tail)))
                  (string->number
                   (substring err (string-length head)
                              (- (string-length err) (string-length tail)))))])
  (check-equal! "child reportStackOverflow: exit 0, nothing on stdout"
                '(0 "") (list (car r) (cadr r)))
  (check! (string-append "child reportStackOverflow: the text: " err)
          (and size (string=? err (string-append head (number->string size) tail))))
  (check! "child reportStackOverflow: the size"
          (and size (= 0 (mod size 8))
               (if (eq? prims-variant 'internal) (> size 0) (= size 0)))))

(check! "physical-memory-bytes: more than 0, whole 4 KB pages"
        (let ([b (physical-memory-bytes)])
          (and (> b 0) (= 0 (mod b 4096)))))
(check-equal! "child setNumCapabilities: 1 is fine, 4 is not"
              '(0 "" "t.ss: setNumCapabilities: not supported in the non-threaded RTS\n")
              (run-child "caps"))

(check-equal! "child shutdownHaskellAndExit: no flushStdHandles" '(7 "" "")
              (run-child "exit-unbound"))
(check-equal! "child shutdownHaskellAndExit: flush, exit 3" '(3 "flushed" "")
              (run-child "exit"))
(check-equal! "child shutdownHaskellAndSignal: SIGTERM, 128 + 15" '(143 "flushed" "")
              (run-child "signal 15 0"))
(check-equal! "child shutdownHaskellAndSignal with -s: dies by signal" '(143 "flushed" "")
              (run-child "signal-stats"))
(let ([text (slurp "build/test-rts-child/stats")])
  (check! "child shutdownHaskellAndSignal with -s: the header first"
          (starts-with? text "'t.ss' +RTS '-s'\n"))
  (check! "child shutdownHaskellAndSignal with -s: the report before the kill"
          (contains? text "\n  INIT    time ")))
(check-equal! "child shutdownHaskellAndExit fast with -s: no flush" '(3 "" "")
              (run-child "exit-stats-fast"))
(check-equal! "child shutdownHaskellAndExit fast with -s: no report"
              "'t.ss' +RTS '-s'\n" (slurp "build/test-rts-child/stats-fast"))
(check-equal! "child shutdownHaskellAndSignal fast: no flush" '(143 "" "")
              (run-child "signal 15 1"))
(check-equal! "child shutdownHaskellAndSignal: SIGTSTP stops, so exit 255"
              '(255 "" "")
              (run-child "signal 20 1"))
(check-equal! "child shutdownHaskellAndSignal: SIGSTOP, exit 255" '(255 "" "")
              (run-child "signal 19 1"))

;; stg_sig_install sets the OS disposition (D296). The child ignores
;; SIGINT first, so the RST shows as ignored -> caught.
(check-equal! "child stg_sig_install: RST on SIGINT, caught, not ignored"
              '(0 "(-1 #f #t)" "")
              (run-child "sig-install"))
(check-equal! "child stg_sig_install: 1 and 64 are signals, IGN sets them"
              '(0 "(-1 -1 #t #t)" "")
              (run-child "sig-edges"))

;; stats-start! wraps the collect-request-handler it finds.
(check-equal! "child stats-start!: the old handler runs inside the new one" '(0 "1" "")
              (run-child "stats-wrap"))

;; Each report: SIGPIPE ignored, SIGPIPE caught, write's result,
;; errno (EPIPE is 32), SIGPIPE ignored in an exec'd grep.
(check-equal! "child SIGPIPE at start: Chez ignores it, the write gets EPIPE"
              '(0 "(#t #f -1 32 #t)" "")
              (run-child "pipe"))
(check-equal! "child install-default-signal-handlers!: caught, EPIPE, default after exec"
              '(0 "(#f #t -1 32 #f)" "")
              (run-child "pipe-handler"))

(system "rm -rf build/test-rts-child")

;; Later files may call set-program-arguments!.
(reset-argv-for-tests!)

;;; split-program-arguments!: the +RTS blocks leave the program's
;;; image, the full one keeps them.

(set-program-arguments! '("/p/prog" "a" "+RTS" "-s" "-RTS" "b" "+RTS" "x"))
(let-values ([(prog rts) (split-program-arguments!)])
  (check-equal! "split-program-arguments!: the two lists"
                (list (bvs "/p/prog" "a" "b") (bvs "-s" "x"))
                (list prog rts)))
(check-equal! "split-program-arguments!: getProgArgv without the blocks"
              (bvs "/p/prog" "a" "b") (argv-of get-prog-argv "split prog"))
(check-equal! "split-program-arguments!: getFullProgArgv keeps them"
              (bvs "/p/prog" "a" "+RTS" "-s" "-RTS" "b" "+RTS" "x")
              (argv-of get-full-prog-argv "split full"))
(check! "split-program-arguments!: raises once argv is in use"
        (chez-error? (lambda () (split-program-arguments!))))
(reset-argv-for-tests!)
