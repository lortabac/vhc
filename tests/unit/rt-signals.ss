;;; Tests for signal delivery (spec §8.7, D296; Note [Signals] in
;;; vhc/runtime/rts.sls). An rt- test: it runs against both variants.
;;;
;;; Every case sends a signal, so every case runs in a child process
;;; (run-child): a bug can only kill the child. The parent checks the
;;; child's exit status (128 + n for signal n), stdout and stderr.
;;; Signals: SIGUSR1 (10), SIGUSR2 (12), SIGALRM (14), SIGINT (2),
;;; Linux numbers.
;;;
;;; The child's runHandlersPtr is a stand-in: (p sig s). It records
;;; (sig si_signo mask label rest-zero?) and frees p. rest-zero? says
;;; bytes 4..127 of p are 0.
(import (chezscheme) (tests harness)
        (only (tests unit-util) run-capture scheme-command slurp))

(define child-dir "build/test-signals-child/dir")
(define child-script (string-append child-dir "/t.ss"))
(define child-status "build/test-signals-child/status")

(system (string-append "rm -rf build/test-signals-child && mkdir -p " child-dir))
(with-output-to-file child-script
  (lambda ()
    (for-each
     write
     '((import (chezscheme) (vhc runtime))
       (define mode (cadr (command-line)))
       (define (call name reps res . args)
         (apply (foreign-call name reps res) args))
       (define (sig-install sig spi)
         (call "stg_sig_install" '(int32 int32 addr) 'int32 sig spi 0))
       (define han -4)
       (define rst -5)
       (define ign -2)
       (define dfl -1)
       ;; Sends sig to this process.
       (define (send! sig)
         (call "kill" '(int32 int32) 'int32 (call "getpid" '() 'int32) sig))
       ;; What the stand-in saw, newest first.
       (define got '())
       (define (rest-zero? p)
         (let loop ([i 4])
           (cond
             [(= i 128) #t]
             [(= (foreign-ref 'unsigned-8 p i) 0) (loop (+ i 1))]
             [else #f])))
       (define (stand-in!)
         (define-top-level-value run-handlers-ptr-name
           (lambda (p sig s)
             (let ([t (current-thread)])
               (set! got (cons (list sig (foreign-ref 'int p 0) (thread-mask t)
                                     (utf8->string (thread-label t))
                                     (rest-zero? p))
                               got)))
             (call "free" '(addr) 'void p)
             0)))
       ;; Some calls and loop heads: the event check runs in there.
       (define (spin!)
         (let loop ([i 0])
           (when (< i 100000)
             (loop (+ i 1)))))
       ;; Yields until (pred), bounded.
       (define (yield-until pred)
         (let loop ([n 0])
           (cond
             [(pred) #t]
             [(= n 100000) #f]
             [else (prim:yield^) (loop (+ n 1))])))
       (define (yield-some!) (yield-until (lambda () #f)))
       ;; The mask on line name ("SigIgn:") of /proc/self/status.
       (define (status-mask name)
         (let ([p (open-input-file "/proc/self/status")] [n (string-length name)])
           (let loop ()
             (let ([l (get-line p)])
               (cond
                 [(eof-object? l) (close-port p) (error 'status-mask "no line" name)]
                 [(and (> (string-length l) n) (string=? (substring l 0 n) name))
                  (close-port p)
                  (string->number (substring l (+ n 1) (string-length l)) 16)]
                 [else (loop)])))))
       ;; Is sig ignored, caught?
       (define (ignored? sig) (logbit? (- sig 1) (status-mask "SigIgn:")))
       (define (caught? sig) (logbit? (- sig 1) (status-mask "SigCgt:")))
       (define (interrupts-on?)
         (let ([n (disable-interrupts)])
           (enable-interrupts)
           (= n 1)))
       (define (switches)
         (let-values ([(expiries sw) (timer-counts)]) sw))
       ;; A sigset_t with sig in it.
       (define (sigset-of sig)
         (let ([set (make-bytevector 128 0)])
           (call "sigemptyset" '(unlifted) 'int32 set)
           (call "sigaddset" '(unlifted int32) 'int32 set sig)
           set))
       (cond
         [(string=? mode "han")
          ;; Dirty a 128-byte block and free it, so calloc may reuse
          ;; it and must zero it.
          (let ([q (call "malloc" '(word64) 'addr 128)])
            (let loop ([i 0])
              (when (< i 128)
                (foreign-set! 'unsigned-8 q i 255)
                (loop (+ i 1))))
            (call "free" '(addr) 'void q))
          (stand-in!)
          ;; Main is masked: the handler thread is not.
          (thread-mask-set! (current-thread) 1)
          (sig-install 10 han)
          (let* ([q0 (run-queue-length)]
                 [s0 (switches)])
            (send! 10)
            (spin!)
            ;; Queued, not run; main goes on, no switch.
            (let ([queued (- (run-queue-length) q0)]
                  [ran (length got)]
                  [same-slice (= s0 (switches))])
              (yield-some!)
              (write (list queued ran same-slice (reverse got) (interrupts-on?)
                           (caught? 10)))))]
         [(string=? mode "rst")
          (stand-in!)
          (sig-install 10 rst)
          (let ([before (caught? 10)])
            (send! 10)
            (yield-until (lambda () (pair? got)))
            (yield-some!)
            (write (list before (length got) (caught? 10) (ignored? 10)
                         (sig-install 10 dfl))))]
         [(string=? mode "rst-twice")
          ;; Chez queues both before the first handler resets.
          (stand-in!)
          (sig-install 10 rst)
          (disable-interrupts)
          (send! 10)
          (send! 10)
          (display "sent")
          (flush-output-port)
          (enable-interrupts)
          (display " alive")
          (flush-output-port)]
         [(string=? mode "ign-dfl")
          (stand-in!)
          (sig-install 10 ign)
          (let ([ign10 (ignored? 10)])
            (send! 10)
            (spin!)
            (yield-some!)
            (sig-install 12 han)
            (let ([cgt12 (caught? 12)])
              (sig-install 12 dfl)
              (write (list ign10 got cgt12 (caught? 12) (ignored? 12)))))]
         [(string=? mode "dfl-before")
          ;; Changed to DFL before the handler ran: no thread.
          (stand-in!)
          (sig-install 10 han)
          (disable-interrupts)
          (send! 10)
          (sig-install 10 dfl)
          (enable-interrupts)
          (spin!)
          (yield-some!)
          (write (list got (run-queue-length)))]
         [(string=? mode "flag-off")
          (stand-in!)
          (set-install-signal-handlers! #f)
          (sig-install 10 han)
          (sig-install 12 rst)
          (send! 10)
          (send! 12)
          (spin!)
          (yield-some!)
          ;; RST still resets.
          (write (list got (run-queue-length) (caught? 12)))]
         [(string=? mode "eintr")
          ;; Main waits on an MVar, a sleeper sleeps 3 s: the idle
          ;; loop is in poll. SIGALRM comes after 0.2 s and its
          ;; handler thread fills the MVar.
          (let ([m (prim:newMVar^)])
            (define-top-level-value run-handlers-ptr-name
              (lambda (p sig s)
                (call "free" '(addr) 'void p)
                (prim:putMVar^ m sig)))
            (sig-install 14 han)
            (prim:fork^ (lambda (s) (prim:delay^ 3000000) 0))
            (prim:yield^)
            (let ([t0 (rts:getMonotonicNSec)])
              (call "ualarm" '(word32 word32) 'word32 200000 0)
              (let ([v (prim:takeMVar^ m)])
                (write (list v (< (- (rts:getMonotonicNSec) t0) 1500000000))))))]
         [(string=? mode "before-idle")
          ;; A signal Chez defers before the idle loop's poll: main
          ;; sends it with interrupts off, then blocks at once, with
          ;; no window, and a sleeper makes the idle poll wait 2 s.
          ;; The window before the poll starts the handler thread,
          ;; which wakes main.
          (let ([main (current-thread)])
            (define-top-level-value run-handlers-ptr-name
              (lambda (p sig s)
                (call "free" '(addr) 'void p)
                (wake! main sig)
                0))
            (sig-install 10 han)
            (prim:fork^ (lambda (s) (prim:delay^ 2000000) 0))
            (prim:yield^)
            (let ([t0 (rts:getMonotonicNSec)])
              (disable-interrupts)
              (send! 10)
              (let ([v (block! 'mvar 1 (lambda () 0))])
                (write (list v (sleeper-count)
                             (< (- (rts:getMonotonicNSec) t0) 500000000))))))]
         [(string=? mode "two")
          ;; Two signals at one event check: two threads, arrival order.
          (stand-in!)
          (sig-install 10 han)
          (sig-install 12 han)
          (disable-interrupts)
          (send! 10)
          (send! 12)
          (enable-interrupts)
          (yield-until (lambda () (= (length got) 2)))
          (yield-some!)
          (write (map car (reverse got)))]
         [(string=? mode "unbound")
          ;; No runHandlersPtr: the thread frees p and ends.
          (sig-install 10 han)
          (send! 10)
          (spin!)
          (let ([live (live-thread-count)])
            (yield-until (lambda () (= (live-thread-count) 1)))
            (write (list live (live-thread-count))))]
         [(string=? mode "start")
          ;; Program start: SIGINT to SIG_DFL. Then base's RST: the
          ;; first SIGINT runs the handler, the second kills.
          (stand-in!)
          (let ([caught-at-boot (caught? 2)])
            (install-default-signal-handlers!)
            (let ([after (list (caught? 2) (ignored? 2))])
              (sig-install 2 rst)
              (call "raise" '(int32) 'int32 2)
              (yield-until (lambda () (pair? got)))
              (write (list caught-at-boot after (length got)))
              (flush-output-port)
              (call "raise" '(int32) 'int32 2)
              (display " alive")))]
         [(string=? mode "rst-again")
          ;; A new RST install after the reset: the next signal runs
          ;; the handler again, it doesn't kill.
          (stand-in!)
          (sig-install 10 rst)
          (send! 10)
          (yield-until (lambda () (= (length got) 1)))
          (sig-install 10 rst)
          (send! 10)
          (yield-until (lambda () (= (length got) 2)))
          (write (length got))]
         [(string=? mode "no-eval")
          ;; The handler builds no foreign procedure: stg_sig_install
          ;; built them all, so nothing evals in the handler.
          (stand-in!)
          (sig-install 10 rst)
          ;; Signal 0 sends nothing, but builds send!'s own procedures.
          (send! 0)
          (let ([n0 (foreign-procedure-cache-count)])
            (send! 10)
            (spin!)
            (let ([n1 (foreign-procedure-cache-count)])
              (yield-until (lambda () (pair? got)))
              (write (list (- n1 n0) (length got)))))]
         [(string=? mode "ign-after")
          ;; IGN set after the signal came: GHC skips only DFL, so the
          ;; thread still starts.
          (stand-in!)
          (sig-install 10 han)
          (disable-interrupts)
          (send! 10)
          (sig-install 10 ign)
          (enable-interrupts)
          (yield-until (lambda () (pair? got)))
          (write (map car got))]
         [(string=? mode "test-reset")
          ;; reset-signals-for-tests! puts the dispositions back.
          (sig-install 10 han)
          (sig-install 12 ign)
          (let ([before (list (caught? 10) (ignored? 12))])
            (reset-signals-for-tests!)
            (write (list before (caught? 10) (ignored? 10) (caught? 12) (ignored? 12))))]
         [(string=? mode "die-blocked")
          ;; SIGTERM blocked: shutdownHaskellAndSignal unblocks it and
          ;; still dies by it.
          (call "sigprocmask" '(int32 unlifted addr) 'int32 0 (sigset-of 15) 0)
          (rts:shutdownHaskellAndSignal 15 1)
          (display "alive")]
         [(string=? mode "die-flush")
          ;; Chez's console port is flushed before the kill.
          (display "partial")
          (rts:shutdownHaskellAndSignal 15 1)]
         [else (display "bad mode")]))))
  'replace)

;; Runs the child with args, killed after 60 s. The list of its exit
;; status, stdout and stderr.
(define (run-child args)
  (let-values ([(status out err)
                (run-capture (string-append "timeout -s KILL 60 " (scheme-command)
                                            " --script " child-script " " args
                                            "; echo $? >" child-status))])
    (list (string->number (car (words (slurp child-status)))) out err)))

;; str split at newlines and spaces, empty parts dropped.
(define (words str)
  (let loop ([cs (string->list str)] [cur '()] [acc '()])
    (define (flush) (if (null? cur) acc (cons (list->string (reverse cur)) acc)))
    (cond
      [(null? cs) (reverse (flush))]
      [(memv (car cs) '(#\space #\newline)) (loop (cdr cs) '() (flush))]
      [else (loop (cdr cs) (cons (car cs) cur) acc)])))

;; Each: one more queued thread, nothing run yet, no switch; then
;; (sig si_signo mask label rest-zero?) once; interrupts on; still
;; caught (HAN doesn't reset).
(check-equal! "HAN: queued, not run; one unmasked labelled thread, zero buffer"
              '(0 "(1 0 #t ((10 10 0 \"signal handler thread\" #t)) #t #t)" "")
              (run-child "han"))

;; Caught before; one thread; then neither caught nor ignored; the
;; table keeps RST.
(check-equal! "RST: one thread, the disposition back to default, the table keeps RST"
              '(0 "(#t 1 #f #f -5)" "")
              (run-child "rst"))

;; SIGUSR1's default kills: 128 + 10.
(check-equal! "RST: a second signal queued before the reset kills"
              '(138 "sent" "")
              (run-child "rst-twice"))

(check-equal! "IGN ignores, no thread; DFL takes the Chez handler off"
              '(0 "(#t () #t #f #f)" "")
              (run-child "ign-dfl"))

(check-equal! "DFL before the handler ran: no thread"
              '(0 "(() 0)" "")
              (run-child "dfl-before"))

(check-equal! "install-signal-handlers? off: no thread, RST still resets"
              '(0 "(() 0 #f)" "")
              (run-child "flag-off"))

(check-equal! "EINTR in the idle loop starts the thread"
              '(0 "(14 #t)" "")
              (run-child "eintr"))

(check-equal! "a signal deferred before the idle poll: the thread starts at once"
              '(0 "(10 1 #t)" "")
              (run-child "before-idle"))

(check-equal! "two signals at one event check: two threads, arrival order"
              '(0 "(10 12)" "")
              (run-child "two"))

(check-equal! "no runHandlersPtr: the thread ends"
              '(0 "(2 1)" "")
              (run-child "unbound"))

;; Chez catches SIGINT at boot; after the defaults it is neither
;; caught nor ignored; one thread; the second SIGINT kills, 128 + 2.
(check-equal! "program start: SIGINT default; RST then two SIGINTs"
              '(130 "(#t (#f #f) 1)" "")
              (run-child "start"))

(check-equal! "RST installed again after the reset: two handler runs, no death"
              '(0 "2" "")
              (run-child "rst-again"))

(check-equal! "the handler builds no foreign procedure (no eval in it)"
              '(0 "(0 1)" "")
              (run-child "no-eval"))

(check-equal! "IGN set after the signal came: the thread still starts"
              '(0 "(10)" "")
              (run-child "ign-after"))

;; Before: (caught ignored); then 10 and 12 neither caught nor ignored.
(check-equal! "reset-signals-for-tests!: dispositions back to default"
              '(0 "((#t #t) #f #f #f #f)" "")
              (run-child "test-reset"))

;; SIGTERM: 128 + 15.
(check-equal! "shutdownHaskellAndSignal: a blocked signal still kills"
              '(143 "" "")
              (run-child "die-blocked"))

(check-equal! "shutdownHaskellAndSignal: Chez's console port flushed first"
              '(143 "partial" "")
              (run-child "die-flush"))

(system "rm -rf build/test-signals-child")
