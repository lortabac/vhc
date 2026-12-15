;;; Writes the timer hook object for run.sh (spike S4). Usage:
;;;   scheme --script hook.ss OUT
;;; OUT gets one plain fasl object. run.sh puts it in each exe after
;;; the #! line, before the runtime. README.md, "Method", says why.
;;;
;;; At load it reads S4_TIMER (N: ticks per re-arm, MS: milliseconds):
;;;   unset or ""   nothing (config base)
;;;   arm:N         the handler only re-arms (config arm)
;;;   clock:N:MS    the handler reads the monotonic clock. When MS ms
;;;                 have passed since the slice started, a new slice
;;;                 starts (a switch with one thread) and is counted.
;;;                 It always re-arms (config clock)
;;;   link:N:MS     as clock, plus a walk of the segments below the
;;;                 current one ($current-stack-link) at each expiry.
;;;                 No capture (config link: D125's check)
;;;   walk:N:MS     as clock, plus a call/1cc and a stack walk at each
;;;                 expiry (config walk)
;;;   cal:N:OUT     counts expiries. At exit writes "ticks elapsed_ns
;;;                 expiries N" to OUT. ticks is (expiries - 1) * N.
;;;                 elapsed_ns is the time from the first to the last
;;;                 expiry
;;;   slices:N:OUT  keeps each expiry's time (up to 2^20), then walks
;;;                 the stack. At exit writes "slices min_ms med_ms
;;;                 p90_ms max_ms max_words max_segs" to OUT
;;; S4_COUNT_OUT (optional): at exit, "expiries E switches S" to it.
;;; S4_NOARM=1: set the handler but never arm (only to test run.sh's
;;; took-effect check).
;;; A bad S4_TIMER: a message on stderr, exit 3.
;;; The timed configs add one fx+ per expiry (the count): about 50
;;; per second with an expiry every 20 ms.
(import (chezscheme))

(define hook-form
  '(let ()
     (define (bad msg)
       (let ([e (current-error-port)])
         (display "s4 hook: " e)
         (display msg e)
         (newline e)
         (flush-output-port e)
         (exit 3)))

     (define (now-ns)
       (let ([t (current-time 'time-monotonic)])
         (+ (* (time-second t) 1000000000) (time-nanosecond t))))

     ;; "a:b:c" -> ("a" "b" "c")
     (define (split s)
       (let loop ([i 0] [start 0] [acc '()])
         (cond
           [(= i (string-length s))
            (reverse (cons (substring s start i) acc))]
           [(char=? (string-ref s i) #\:)
            (loop (+ i 1) (+ i 1) (cons (substring s start i) acc))]
           [else (loop (+ i 1) start acc)])))

     (define (count-arg s lo what)
       (let ([n (string->number s 10)])
         (unless (and (fixnum? n) (>= n lo))
           (bad (string-append "bad " what " in S4_TIMER: " s)))
         n))

     (define spec (or (getenv "S4_TIMER") ""))
     (define count-out
       (let ([s (getenv "S4_COUNT_OUT")])
         (and s (> (string-length s) 0) s)))
     (define no-arm? (equal? (getenv "S4_NOARM") "1"))
     (define parts (if (string=? spec "") '() (split spec)))
     (define kind (if (null? parts) "base" (car parts)))
     (define expiries 0)
     (define switches 0)
     (define sink 0)

     ;; Sums $continuation-stack-clength (words) from K down to
     ;; $null-continuation. Sets segs.
     (define segs 0)
     (define (stack-words! k)
       (let loop ([k k] [w 0] [s 0])
         (if (eq? k #%$null-continuation)
             (begin (set! segs s) w)
             (loop (#%$continuation-link k)
                   (fx+ w (#%$continuation-stack-clength k))
                   (fx+ s 1)))))

     ;; Thunks run at exit, before the old handler.
     (define at-exit '())

     (define (write-line path line)
       (guard (c [#t (bad (string-append "cannot write " path))])
         (call-with-output-file path
           (lambda (p) (put-string p line) (put-string p "\n"))
           'replace)))

     ;; The numbers, space separated. Inexact ones to 3 decimals.
     (define (nums . xs)
       (let loop ([xs xs] [acc ""])
         (if (null? xs)
             acc
             (let* ([x (car xs)]
                    [s (if (and (number? x) (inexact? x))
                           (number->string (/ (round (* x 1000)) 1000))
                           (number->string x))])
               (loop (cdr xs) (if (string=? acc "") s (string-append acc " " s)))))))

     (define (arm! n handler)
       (timer-interrupt-handler handler)
       (unless no-arm? (set-timer n)))

     ;; OUT of "kind:N:OUT". It may hold a colon: take the rest.
     (define (out-arg)
       (substring spec
                  (+ (string-length kind) (string-length (cadr parts)) 2)
                  (string-length spec)))

     (cond
       [(string=? kind "base")
        (unless (null? parts) (bad spec))]
       [(string=? kind "arm")
        (unless (= (length parts) 2) (bad (string-append "want arm:N: " spec)))
        (let ([n (count-arg (cadr parts) 1 "N")])
          (arm! n (lambda ()
                    (set! expiries (fx+ expiries 1))
                    (set-timer n))))]
       [(member kind '("clock" "link" "walk"))
        (unless (= (length parts) 3)
          (bad (string-append "want " kind ":N:MS: " spec)))
        (let* ([n (count-arg (cadr parts) 1 "N")]
               [slice-ns (* 1000000 (count-arg (caddr parts) 0 "MS"))]
               [link? (string=? kind "link")]
               [walk? (string=? kind "walk")]
               [slice-start (now-ns)])
          (arm! n (lambda ()
                    (set! expiries (fx+ expiries 1))
                    (let ([t (now-ns)])
                      (when (>= (- t slice-start) slice-ns)
                        (set! slice-start t)
                        (set! switches (fx+ switches 1))))
                    (when link?
                      (set! sink (stack-words! (#%$current-stack-link))))
                    (when walk?
                      (call/1cc (lambda (k) (set! sink (stack-words! k)))))
                    (set-timer n))))]
       [(string=? kind "cal")
        (unless (>= (length parts) 3) (bad (string-append "want cal:N:OUT: " spec)))
        (let ([n (count-arg (cadr parts) 1 "N")]
              [out (out-arg)]
              [first 0]
              [last 0])
          (set! at-exit
                (cons (lambda ()
                        (write-line out (nums (* (max 0 (- expiries 1)) n)
                                              (- last first) expiries n)))
                      at-exit))
          (arm! n (lambda ()
                    (set! expiries (fx+ expiries 1))
                    (let ([t (now-ns)])
                      (when (= expiries 1) (set! first t))
                      (set! last t))
                    (set-timer n))))]
       [(string=? kind "slices")
        (unless (>= (length parts) 3) (bad (string-append "want slices:N:OUT: " spec)))
        (let* ([n (count-arg (cadr parts) 1 "N")]
               [out (out-arg)]
               [cap (expt 2 20)]
               [stamps (make-fxvector cap 0)]
               [max-words 0]
               [max-segs 0])
          (set! at-exit
                (cons (lambda ()
                        (let* ([m (min expiries cap)]
                               [d (let diffs ([i 1] [acc '()])
                                    (if (>= i m)
                                        acc
                                        (diffs (+ i 1)
                                               (cons (- (fxvector-ref stamps i)
                                                        (fxvector-ref stamps (- i 1)))
                                                     acc))))]
                               [v (list->vector (sort < d))]
                               [k (vector-length v)]
                               [at (lambda (q)
                                     (if (= k 0)
                                         0
                                         (let ([i (min (- k 1) (quotient (* q k) 100))])
                                           (/ (vector-ref v i) 1e6))))]
                               [top (if (= k 0) 0 (/ (vector-ref v (- k 1)) 1e6))])
                          (write-line out (nums k (at 0) (at 50) (at 90) top
                                                max-words max-segs))))
                      at-exit))
          (arm! n (lambda ()
                    (let ([t (now-ns)])
                      (when (fx< expiries cap)
                        (fxvector-set! stamps expiries t)))
                    (set! expiries (fx+ expiries 1))
                    (call/1cc
                     (lambda (k)
                       (let ([w (stack-words! k)])
                         (when (> w max-words) (set! max-words w))
                         (when (> segs max-segs) (set! max-segs segs)))))
                    (set-timer n))))]
       [else (bad (string-append "unknown config: " spec))])

     (when count-out
       (set! at-exit
             (cons (lambda ()
                     (let ([line (string-append "expiries " (number->string expiries)
                                                " switches " (number->string switches))])
                       (write-line count-out line)))
                   at-exit)))

     (unless (null? at-exit)
       (let ([old (exit-handler)]
             [thunks at-exit])
         (exit-handler
          (lambda args
            (set-timer 0)
            (for-each (lambda (f) (f)) thunks)
            (apply old args)))))))

(define (die msg)
  (display (string-append "hook.ss: " msg "\n") (current-error-port))
  (exit 2))

(let ([args (command-line-arguments)])
  (unless (= (length args) 1) (die "usage: scheme --script hook.ss OUT"))
  (parameterize ([optimize-level 2]
                 [compile-profile #f]
                 [generate-inspector-information #f]
                 [generate-procedure-source-information #f]
                 [fasl-compressed #f])
    (call-with-port (open-file-output-port (car args) (file-options no-fail))
      (lambda (port) (compile-to-port (list hook-form) port)))))
