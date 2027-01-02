;;; Writes the count hook object for run.sh (spike S4, M4/S07).
;;; Usage:
;;;   scheme --script count.ss OUT
;;; OUT gets one plain fasl object. run.sh puts it after the #! line
;;; of a copy of each exe, for the took-effect runs only. The timed
;;; runs never load it.
;;;
;;; At load: if S4_COUNT_OUT is set and not empty, it wraps
;;; exit-handler. Nothing else.
;;; Which exit-handler: --script runs the file inside a parameterize
;;; of exit-handler (Chez s/7.ss, $script). The Haskell threads run
;;; in the null continuation, outside it, so the runtime's exit calls
;;; the outer handler. So the hook steps out to the null continuation,
;;; wraps the handler there, and jumps back into the load, as the
;;; scheduler does at each switch.
;;; At an exit from a Haskell thread: it puts back the old handler (so
;;; an exit inside does not loop), stops the timer, and reads these
;;; through eval and environment:
;;;   from (vhc runtime sched): timer-counts (expiries, switches),
;;;   check-expiry-count, scheduler-quantum, stack-limit-words,
;;;   scheduler-tick-rate, last-walk-hops;
;;;   from (vhc runtime prims): prims-variant.
;;; Then it writes one line to S4_COUNT_OUT:
;;;   expiries E switches S checks C quantum Q stack-limit W
;;;   tick-rate T walk-hops H prims-variant V
;;; and calls the old handler with the same args.
;;; The libraries are loaded by then: the exe's runtime objects
;;; register them (Note [Executable] in vhc/backend/link.sls). This
;;; object loads before them, so it imports only (chezscheme).
;;; No count file: a death by a signal (SIGINT, SIGTERM), a Chez abort
;;; (a full heap), or an exit before run-main-thread! (bad RTS flags,
;;; --info). run.sh then says "no count file" or an unexpected exit,
;;; never wrong numbers.
;;; On an error in the hook: "s4 hook: ..." on stderr, then exit 3.
;;; S4_TEST_BADLIB=1: ask for (vhc runtime schedx), to test that path.
;;; It uses Chez internals (#%$null-continuation), fine for a spike.
(import (chezscheme))

(define hook-form
  '(let ([out (getenv "S4_COUNT_OUT")])
     (when (and out (> (string-length out) 0))
       (let ([lib (let ([v (getenv "S4_TEST_BADLIB")])
                    (if (and v (string=? v "1"))
                        '(vhc runtime schedx)
                        '(vhc runtime sched)))])
         (define (number->text x)
           (if (and (number? x) (inexact? x))
               (number->string (/ (round (* x 1000)) 1000))
               (number->string x)))

         ;; The counts, as the line for S4_COUNT_OUT.
         (define (count-line)
           (let ([env (environment
                       (list 'only lib 'timer-counts 'check-expiry-count
                             'scheduler-quantum 'stack-limit-words
                             'scheduler-tick-rate 'last-walk-hops))]
                 [variant (eval 'prims-variant
                                (environment '(only (vhc runtime prims) prims-variant)))])
             (define (get name) ((eval name env)))
             (let-values ([(e s) (get 'timer-counts)])
               (string-append
                "expiries " (number->text e)
                " switches " (number->text s)
                " checks " (number->text (get 'check-expiry-count))
                " quantum " (number->text (get 'scheduler-quantum))
                " stack-limit " (number->text (get 'stack-limit-words))
                " tick-rate " (number->text (get 'scheduler-tick-rate))
                " walk-hops " (number->text (get 'last-walk-hops))
                " prims-variant " (symbol->string variant)))))

         ;; Says what went wrong on stderr, then exits 3 through old.
         (define (fail c old)
           (let ([e (current-error-port)])
             (display "s4 hook: " e)
             (if (condition? c)
                 (display-condition c e)
                 (display c e))
             (newline e)
             (flush-output-port e)
             (old 3)))

         ;; Wraps old, the exit-handler in effect now.
         (define (wrap! old)
           (exit-handler
            (lambda args
              (exit-handler old)
              (set-timer 0)
              (guard (c [else (fail c old)])
                (let ([line (count-line)])
                  (call-with-output-file out
                    (lambda (p) (put-string p line) (newline p))
                    'replace)))
              (apply old args))))

         ;; Out to the null continuation, wrap there, back into the load.
         (call/cc
          (lambda (back)
            (call-in-continuation
             #%$null-continuation
             (lambda ()
               (wrap! (exit-handler))
               (back (void))))))))))

(define (die msg)
  (display (string-append "count.ss: " msg "\n") (current-error-port))
  (exit 2))

(let ([args (command-line-arguments)])
  (unless (= (length args) 1) (die "usage: scheme --script count.ss OUT"))
  (parameterize ([optimize-level 2]
                 [compile-profile #f]
                 [generate-inspector-information #f]
                 [generate-procedure-source-information #f]
                 [fasl-compressed #f])
    (call-with-port
     (open-file-output-port (car args) (file-options no-fail))
     (lambda (port) (compile-to-port (list hook-form) port)))))
