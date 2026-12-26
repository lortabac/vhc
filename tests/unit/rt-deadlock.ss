;;; Tests for the deadlock loop (D297; Note [Deadlock] in
;;; vhc/runtime/sched.sls): the step, the wait for a signal, the
;;; give-up, --install-signal-handlers. An rt- test: it runs against
;;; both variants.
;;;
;;; The loop exits, waits for signals or hangs, so every case but the
;;; last two runs in a child process (run-child), killed after 10 s: a
;;; hang fails fast. Most children run main through hs-main, which
;;; sets the hooks and runs main in an empty continuation.
;;;
;;; run! wraps each such main. It first forks one thread and yields,
;;; so the thread runs and ends (the warm-up). In the portable
;;; variant the first thread start captures the continuation of that
;;; moment for good, with every frame under it
;;; (run-in-empty-continuation in (vhc runtime prims)). After the
;;; warm-up those frames hold nothing the test needs to die. run!
;;; also turns the collect-request-handler off, so only the step
;;; collects.
;;;
;;; base is not loaded: the payloads are the placeholder symbols, and
;;; runHandlersPtr and flushStdHandles are stand-ins, bound by name.
;;; main's MVar is a top-level define: main stays reachable. The prog
;;; name is t.ss. Signals: SIGUSR1 (10), SIGALRM (14), SIGINT (2),
;;; SIGPIPE (13), Linux numbers.
(import (chezscheme) (tests harness)
        (only (tests unit-util) starts-with? contains?)
        (only (tests rt-util) interrupts-on? child-start! child-run child-run-with
              child-end! c-logger c-logger-runs join! step!)
        (only (vhc runtime sched) set-deadlock-hooks! block! main-thread? deadlock-hooks)
        (only (vhc runtime thread) current-thread)
        (only (vhc runtime gc) deadlock-step! reset-gc-for-tests! pending-c-finalizer-count
              rts:performMajorGC)
        (only (vhc runtime rts) set-exit-c-finalizers! no-threads-exit!
              reset-exit-for-tests! exit-state)
        (only (vhc runtime weak) prim:mkWeakNoFinalizer^ prim:addCFinalizerToWeak^)
        (only (vhc runtime control) reset-haskell-state!))

(child-start!
 "deadlock"
 '((import (chezscheme) (vhc runtime))
   (define mode (cadr (command-line)))
   (define (call name reps res . args)
     (apply (foreign-call name reps res) args))
   (define (sig-install sig spi)
     (call "stg_sig_install" '(int32 int32 addr) 'int32 sig spi 0))
   ;; GHC's STG_SIG_HAN: a Haskell handler.
   (define stg-sig-han -4)
   (define (say x) (display x) (flush-output-port))
   ;; main's MVar, and one nobody fills.
   (define main-mv (prim:newMVar^))
   (define held (prim:newMVar^))
   ;; A key that stays alive: its weak's C finalizer runs at exit.
   (define live-key (list 'live))
   ;; Runs (body) as main through hs-main, with rts in argv.
   (define (run! body . rts)
     (define-top-level-value 'dl-main
       (lambda (s)
         (collect-request-handler void)
         (prim:fork^ (lambda (s) 0))
         (prim:yield^)
         (body)
         0))
     (hs-main '() (cons "t.ss" rts) 'dl-main "t.ss"))
   ;; A weak on a key nothing holds, with Haskell finalizer f.
   (define (weak-on-dropped-key! f)
     (prim:mkWeak^ (list 'key) 0 f)
     (void))
   ;; The mask on line name ("SigIgn:") of /proc/self/status.
   (define (status-mask name)
     (let ([port (open-input-file "/proc/self/status")]
           [len (string-length name)])
       (let loop ()
         (let ([line (get-line port)])
           (cond
             [(eof-object? line)
              (close-port port)
              (error 'status-mask "no line" name)]
             [(and (> (string-length line) len)
                   (string=? (substring line 0 len) name))
              (close-port port)
              (string->number (substring line (+ len 1) (string-length line)) 16)]
             [else (loop)])))))
   ;; SIGINT and SIGPIPE: (caught ignored caught ignored).
   (define (dispositions)
     (let ([caught (status-mask "SigCgt:")] [ignored (status-mask "SigIgn:")])
       (list (logbit? 1 caught) (logbit? 1 ignored)
             (logbit? 12 caught) (logbit? 12 ignored))))
   (cond
     [(string=? mode "finalizer")
      ;; The step finds the dead key: its finalizer fills main-mv.
      (run! (lambda ()
              (weak-on-dropped-key! (lambda (s) (prim:putMVar^ main-mv 7) 0))
              (say (prim:takeMVar^ main-mv))))]
     [(string=? mode "unreachable")
      ;; main blocks on an MVar only it holds.
      (run! (lambda ()
              (prim:catch^ (lambda (s)
                             (prim:takeMVar^ (prim:newMVar^))
                             (say "woke")
                             0)
                           (lambda (e s) (say e) 0))))]
     [(string=? mode "other")
      ;; A thread blocked on an MVar only it holds is resurrected,
      ;; and wakes main.
      (run! (lambda ()
              (prim:fork^ (lambda (s)
                            (prim:catch^
                             (lambda (s) (prim:takeMVar^ (prim:newMVar^)) 0)
                             (lambda (e s) (prim:putMVar^ main-mv e) 0))))
              (prim:yield^)
              (say (prim:takeMVar^ main-mv))))]
     [(string=? mode "give-up")
      (define-top-level-value flush-std-handles-name
        (lambda (s) (say "flushed\n") 0))
      (run! (lambda () (prim:takeMVar^ main-mv)))]
     [(string=? mode "flag-off")
      ;; A handler, but the flag is off: no wait.
      (run! (lambda ()
              (sig-install 10 stg-sig-han)
              (prim:takeMVar^ main-mv))
            "+RTS" "--install-signal-handlers=no" "-RTS")]
     [(string=? mode "wait")
      ;; SIGALRM every 0.2 s. The first handler thread does
      ;; nothing and ends: the loop waits again. The second fills
      ;; main-mv. The wait blocks: it takes little CPU time.
      (let ([n 0])
        (define-top-level-value run-handlers-ptr-name
          (lambda (p sig s)
            (call "free" '(addr) 'void p)
            (set! n (+ n 1))
            (when (= n 2) (prim:putMVar^ main-mv n))
            0))
        (run! (lambda ()
                (sig-install 14 stg-sig-han)
                (call "ualarm" '(word32 word32) 'word32 200000 200000)
                (let* ([cpu0 (cpu-time)]
                       [v (prim:takeMVar^ main-mv)]
                       [cpu-ms (- (cpu-time) cpu0)])
                  (call "ualarm" '(word32 word32) 'word32 0 0)
                  (say (list v (< cpu-ms 100)))))))]
     [(string=? mode "step-signal")
      ;; The step's C finalizer raises SIGUSR1, with interrupts
      ;; off: Chez defers it. The window before poll runs its
      ;; handler.
      (define-top-level-value run-handlers-ptr-name
        (lambda (p sig s)
          (call "free" '(addr) 'void p)
          (prim:putMVar^ main-mv sig)))
      (run! (lambda ()
              (sig-install 10 stg-sig-han)
              (let ([w (prim:mkWeakNoFinalizer^ (list 'key) 0)])
                (prim:addCFinalizerToWeak^ (foreign-entry "raise") 10 0 0 w))
              (rts:performMajorGC)
              (say (list (pending-c-finalizer-count) (prim:takeMVar^ main-mv)))))]
     [(string=? mode "flush-blocks")
      ;; The give-up's flush blocks on held: the loop gives up
      ;; again, and exits with no flush. The exit C finalizer
      ;; (putchar 'A') and the -s report still run.
      (define-top-level-value flush-std-handles-name
        (lambda (s) (prim:takeMVar^ held)))
      (run! (lambda ()
              (let ([w (prim:mkWeakNoFinalizer^ live-key 0)])
                (prim:addCFinalizerToWeak^ (foreign-entry "putchar") 65 0 0 w))
              (prim:takeMVar^ main-mv))
            "+RTS" "-s" "-RTS")]
     [(string=? mode "sleeper")
      ;; A thread sleeps 50 ms, then fills main-mv: a sleeper keeps
      ;; the deadlock loop off.
      (run! (lambda ()
              (prim:fork^ (lambda (s)
                            (prim:delay^ 50000)
                            (prim:putMVar^ main-mv 'slept)))
              (say (prim:takeMVar^ main-mv))))]
     [(string=? mode "io-waiter")
      ;; A thread waits to read stdin (a pipe written after 0.3 s),
      ;; then fills main-mv: an IO waiter keeps the loop off.
      (run! (lambda ()
              (prim:fork^ (lambda (s)
                            (prim:waitRead^ 0)
                            (prim:putMVar^ main-mv 'read)))
              (say (prim:takeMVar^ main-mv))))]
     [(string=? mode "init-off")
      (let ([boot (dispositions)])
        (set-install-signal-handlers! #f)
        (init-signal-handlers!)
        (write (list boot (dispositions))))]
     [(string=? mode "init-on")
      (init-signal-handlers!)
      (write (dispositions))]
     [(string=? mode "start-off")
      ;; hs-main with =no: SIGINT and SIGPIPE at their defaults.
      (run! (lambda () (say (format "~s" (dispositions))))
            "+RTS" "--install-signal-handlers=no" "-RTS")]
     [else (display "bad mode")])))

;; Runs the child with args, killed after 10 s: (status stdout
;; stderr). stdin: a shell command piped into the child, or #f. With
;; merge?, stderr goes to stdout.
(define (run-child-with args stdin merge?)
  (child-run-with "deadlock" args 10 stdin merge?))

(define (run-child args) (run-child-with args #f #f))

(define no-threads "t.ss: no threads to run: infinite loop or deadlock?\n")

(check-equal! "the step: a finalizer fills main's MVar"
              '(0 "7" "")
              (run-child "finalizer"))

(check-equal! "the step: an unreachable main gets BlockedIndefinitelyOnMVar"
              '(0 "BlockedIndefinitelyOnMVar" "")
              (run-child "unreachable"))

(check-equal! "the step: a resurrected thread wakes main"
              '(0 "BlockedIndefinitelyOnMVar" "")
              (run-child "other"))

;; The flush, then the message, then shutdownHaskellAndExit's own
;; flush, exit 1.
(check-equal! "give-up: no handler, flush, message, exit 1"
              (list 1 (string-append "flushed\n" no-threads "flushed\n") "")
              (run-child-with "give-up" #f #t))

(check-equal! "give-up: --install-signal-handlers=no, a handler: exit 1"
              (list 1 "" no-threads)
              (run-child "flag-off"))

(check-equal! "wait: two signals, the loop waits again after the first, no busy loop"
              '(0 "(2 #t)" "")
              (run-child "wait"))

(check-equal! "wait: a signal raised in the step runs in the window before poll"
              '(0 "(1 10)" "")
              (run-child "step-signal"))

;; (status stdout message-first? report?)
(check-equal! "give-up: the flush blocks: the message once, C finalizer, -s, exit 1"
              (list 1 "A" #t #t)
              (let ([r (run-child "flush-blocks")])
                (list (car r) (cadr r)
                      (and (starts-with? (caddr r) no-threads)
                           (not (contains? (substring (caddr r)
                                                      (string-length no-threads)
                                                      (string-length (caddr r)))
                                           "no threads")))
                      (contains? (caddr r) "bytes allocated in the heap"))))

(check-equal! "no deadlock: a sleeper keeps the loop off"
              '(0 "slept" "")
              (run-child "sleeper"))

(check-equal! "no deadlock: an IO waiter keeps the loop off"
              '(0 "read" "")
              (run-child-with "io-waiter" "(sleep 0.3; echo x)" #f))

;; Chez at boot: SIGINT caught, SIGPIPE ignored.
(check-equal! "init-signal-handlers!, flag off: SIGINT and SIGPIPE at their defaults"
              '(0 "((#t #f #f #t) (#f #f #f #f))" "")
              (run-child "init-off"))

(check-equal! "init-signal-handlers!, flag on: SIGPIPE caught, SIGINT default"
              '(0 "(#f #f #t #f)" "")
              (run-child "init-on"))

(check-equal! "hs-main with =no: SIGINT and SIGPIPE at their defaults"
              '(0 "(#f #f #f #f)" "")
              (run-child "start-off"))

(child-end! "deadlock")

;;; Tools: no hooks, the Chez error in main's stack

;; Main blocks with nothing else to run: the error, raised in main's
;; stack with no thread current. Then the reset.
(define (check-no-hooks! label)
  (let* ([inside #f]
         [msg (guard (c [(error? c)
                         (set! inside (list (current-thread) (interrupts-on?)))
                         (condition-message c)])
                (disable-interrupts)
                (block! 'nothing 1 (lambda () 0))
                #f)])
    (check-equal! (string-append label ": the Chez error in main's stack")
                  '("no threads to run: infinite loop or deadlock?" (#f #t))
                  (list msg inside))
    (reset-haskell-state!)
    (check! (string-append label ": reset makes main current")
            (main-thread? (current-thread)))))

;; Nothing sets the hooks at load. Using gc's export makes sure gc
;; is loaded.
(check! "tools: gc is loaded" (procedure? deadlock-step!))
(check-no-hooks! "tools")

;; Set, then taken off again.
(set-deadlock-hooks! (lambda () #f) (lambda () (void)))
(set-deadlock-hooks! #f #f)
(check-no-hooks! "hooks taken off")

;;; The test resets: tests/run.ss calls them after each file, so a
;;; file that crashed leaves none of this set for the next files.

;; A weak on a dropped key, with C finalizer c-logger(p).
(define (dead-c! p)
  (let ([w (prim:mkWeakNoFinalizer^ (make-bytevector 8) 0)])
    (prim:addCFinalizerToWeak^ c-logger p 0 0 w)
    (void)))

;; Sets all of it: the hooks, the exit's C finalizers, pending C work,
;; and the deadlock exit's flag. no-threads-exit! queues the exit's
;; thread: the reset drops it before it runs.
(set-deadlock-hooks! (lambda () #f) (lambda () (void)))
(set-exit-c-finalizers! (lambda () (void)))
(dead-c! 7001)
(rts:performMajorGC)
(check! "test resets: joined" (join!))
(disable-interrupts)
(no-threads-exit!)
(reset-haskell-state!)
(enable-interrupts)
(check-equal! "test resets: all set first" '(#t #t #t #t)
              (list (procedure? (car (deadlock-hooks)))
                    (> (pending-c-finalizer-count) 0)
                    (car (exit-state))
                    (cadr (exit-state))))

(reset-gc-for-tests!)
(reset-exit-for-tests!)
(check-equal! "test resets: the hooks are off" '(#f #f) (deadlock-hooks))
(check-equal! "test resets: nothing pending" 0 (pending-c-finalizer-count))
(check-equal! "test resets: the exit's hook and flag are off" '(#f #f) (exit-state))
(step! (collect-maximum-generation))
(check-equal! "test resets: the dropped C work never runs" 0 (c-logger-runs 7001))
