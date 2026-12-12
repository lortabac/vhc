;;; Spike S4, part (3): walking the stack segments of a call/1cc
;;; continuation (D125). Usage:
;;;   scheme -q --optimize-level 2 --script cont.ss [quick]
;;; quick: the same depths, fewer repetitions.
;;; stdout: rows "K<TAB>name<TAB>value...". A check row prints ok or
;;; FAIL, then the values it saw.
;;; Exit:
;;;   0  ok
;;;   1  a fact D125 needs is false: (a), (b), the link check, (d)'s
;;;      results, or a walk that allocates
;;;   2  a bad argument
;;;
;;; A "thread" here is a recursion of depth D (one frame per level,
;;; (+ 1 (f (- n 1)))). At the bottom it captures k with call/1cc and
;;; jumps out to a scheduler continuation, as a blocked thread would.
;;; The scheduler walks k, collects, then resumes k. The walk sums
;;; $continuation-stack-clength over the $continuation-link chain down
;;; to $null-continuation.
;;; Checks:
;;;   (a) k stays one-shot (length /= clength on its top segment) after
;;;       the walk and after a collect
;;;   (b) resuming k gives the right result, and k is shot after
;;;   link: a walk from $current-stack-link (no capture) just before
;;;       the capture, plus k's top segment (the part the capture split
;;;       off, less than one segment), is k's walk. So the link walk is a
;;;       valid -K measure, short by less than one segment
;;;   (c) report only: a full call/cc on top of k promotes it
;;;       (length = clength). T02/T03 must use call/1cc only
;;;   (d) a timer at small N on a deep recursion, with a handler that
;;;       only re-arms, one that also walks from $current-stack-link,
;;;       one that captures, and one that captures and walks. The time
;;;       difference per expiry is the cost, with the knock-on of a
;;;       capture (the split segment). Report only, except that every
;;;       recursion must give the right result, and the link check
;;;       must hold inside the handler too
;;; Spike code, not checked. #%$ names are Chez internals; the product
;;; reaches them through (vhc runtime prims) (spec §8.8).
(import (chezscheme))

(define quick?
  (let ([args (command-line-arguments)])
    (cond
      [(null? args) #f]
      [(and (null? (cdr args)) (string=? (car args) "quick")) #t]
      [else
       (display "usage: scheme -q --optimize-level 2 --script cont.ss [quick]\n"
                (current-error-port))
       (exit 2)])))

(define failed? #f)

(define (row name . vals)
  (display "K\t")
  (display name)
  (for-each (lambda (v) (display "\t") (display v)) vals)
  (newline))

(define (check! name ok? . vals)
  (unless ok? (set! failed? #t))
  (apply row name (if ok? "ok" "FAIL") vals))

(define (now-ns)
  (let ([t (current-time 'time-monotonic)])
    (+ (* (time-second t) 1000000000) (time-nanosecond t))))

;; The walk: words from K down to $null-continuation. The segment
;; count goes in walk-segs. Only fixnum adds and a set! of a fixnum,
;; so it doesn't allocate.
(define walk-segs 0)

(define (stack-words! k)
  (let loop ([k k] [w 0] [s 0])
    (if (eq? k #%$null-continuation)
        (begin (set! walk-segs s) w)
        (loop (#%$continuation-link k)
              (fx+ w (#%$continuation-stack-clength k))
              (fx+ s 1)))))

;; The same walk, summing $continuation-stack-length.
(define (stack-length-words k)
  (let loop ([k k] [w 0])
    (if (eq? k #%$null-continuation)
        w
        (loop (#%$continuation-link k)
              (fx+ w (#%$continuation-stack-length k))))))

(define (one-shot? k)
  (not (= (#%$continuation-stack-length k) (#%$continuation-stack-clength k))))

(define (shot? k)
  (= (#%$continuation-stack-length k) -1))

(define (median xs)
  (let ([v (list->vector (sort < xs))])
    (vector-ref v (quotient (vector-length v) 2))))

;; link-ok? L K: K's walk is L (a link walk taken just before K was
;; captured, in the same frame) plus K's top segment. That segment is
;; the used part of the current one, so it is less than one segment
;; by construction: not checked here.
(define (link-ok? l k)
  (= (stack-words! k) (+ l (#%$continuation-stack-clength k))))

;; The scheduler side. sched-k: where a blocking thread jumps to.
;; done-k: where a finished thread jumps to (never a return, which
;; would go back into a shot continuation).
(define sched-k #f)
(define done-k #f)
(define saved #f)
(define link-words 0)

(define (block!)
  (set! link-words (stack-words! (#%$current-stack-link)))
  (call/1cc
   (lambda (k)
     (set! saved k)
     (sched-k 'blocked))))

(define (f n)
  (if (fx= n 0)
      (block!)
      (fx+ 1 (f (fx- n 1)))))

;; Starts a thread running (f depth). Returns when it blocks. The
;; thread runs in an empty continuation, as T02 plans: its chain has
;; only its own frames, and ends at $null-continuation.
(define (start! depth)
  (call/1cc
   (lambda (s)
     (set! sched-k s)
     (call-in-continuation #%$null-continuation
       (lambda () (done-k (f depth)))))))

;; Resumes saved with V. Returns the thread's result.
(define (resume! v)
  (call/1cc
   (lambda (d)
     (set! done-k d)
     (saved v))))

;; Times REPS walks of K: 11 batches, the median batch, per walk.
(define (walk-ns k reps)
  (let* ([per (max 1 (quotient reps 11))]
         [times
          (let batches ([b 0] [acc '()])
            (if (= b 11)
                acc
                (let ([t0 (now-ns)])
                  (let walks ([i 0])
                    (when (fx< i per)
                      (stack-words! k)
                      (walks (fx+ i 1))))
                  (batches (+ b 1) (cons (/ (- (now-ns) t0) per) acc)))))])
    (values (median times) per)))

;; Bytes allocated by N walks of K, less those of an empty loop.
(define (walk-bytes k n)
  (let* ([b0 (bytes-allocated)]
         [_ (let walks ([i 0])
              (when (fx< i n)
                (stack-words! k)
                (walks (fx+ i 1))))]
         [b1 (bytes-allocated)]
         [_ (let empty ([i 0])
              (when (fx< i n)
                (empty (fx+ i 1))))]
         [b2 (bytes-allocated)])
    (- (- b1 b0) (- b2 b1))))

(define (run-depth! depth reps)
  ;; done-k must be set before start!: a thread that never blocks
  ;; would finish at once. Ours always blocks.
  (set! done-k (lambda (r) (error 'run-depth! "finished without blocking")))
  (start! depth)
  (let* ([k saved]
         [len0 (#%$continuation-stack-length k)]
         [clen0 (#%$continuation-stack-clength k)]
         [words (stack-words! k)]
         [segs walk-segs]
         [len-words (stack-length-words k)]
         [link-ok (link-ok? link-words k)]
         [one-shot-walk? (one-shot? k)])
    (let-values ([(ns per) (walk-ns k reps)])
      (let ([bytes (walk-bytes k per)])
        (collect)
        (let ([one-shot-gc? (one-shot? k)]
              [len1 (#%$continuation-stack-length k)]
              [clen1 (#%$continuation-stack-clength k)])
          (let* ([r (resume! 0)]
                 [shot-after? (shot? k)])
            (row (format "depth-~a" depth) "segments" segs "clength-words" words
                 "length-words" len-words
                 "clength-per-frame" (exact->inexact (/ words depth)))
            (row (format "walk-ns-~a" depth) (exact->inexact ns)
                 (format "median of 11 batches of ~a" per))
            (check! (format "walk-allocates-~a" depth) (<= bytes 0)
                    (format "bytes ~a over ~a walks" bytes per))
            (check! (format "link-walk-~a" depth) link-ok
                    (format "link walk ~a + top segment ~a (of ~a) = walk ~a"
                            link-words clen0 len0 words))
            (check! (format "a-one-shot-~a" depth)
                    (and one-shot-walk? one-shot-gc?)
                    (format "top segment length/clength ~a/~a before, ~a/~a after ~a"
                            len0 clen0 len1 clen1 "walk and collect"))
            (check! (format "b-resume-~a" depth) (and (= r depth) shot-after?)
                    (format "result ~a want ~a, shot after ~a, prints ~a"
                            r depth shot-after?
                            (with-output-to-string (lambda () (display k)))))))))))

(define reps-of
  (if quick?
      '((100 . 10000) (10000 . 1000) (1000000 . 100))
      '((100 . 100000) (10000 . 10000) (1000000 . 1000))))

(for-each (lambda (p) (run-depth! (car p) (cdr p))) reps-of)

;; The cost of a capture at the bottom of a deep recursion: the
;; capture, then the return that underflows into the split segment.
;; cap-sink keeps the compiler from dropping the call/1cc.
(define cap-sink #f)

(define (capture-cost! depth n)
  (define (g d)
    (if (fx= d 0)
        (let captures ([i 0] [acc 0])
          (if (fx= i n)
              acc
              (captures (fx+ i 1) (fx+ acc (call/1cc (lambda (k) (set! cap-sink k) 1))))))
        (fx+ 1 (g (fx- d 1)))))
  (let ([t0 (now-ns)])
    (g depth)
    (exact->inexact (/ (- (now-ns) t0) n))))

(row "capture-ns" (capture-cost! 1000 (if quick? 100000 1000000))
     "call/1cc at depth 1000, returning at once")

;; (c) A full call/cc on top of a one-shot k.
(define promoted 'unset)

(define (c-thread!)
  (call/1cc
   (lambda (k)
     (let ([before? (one-shot? k)])
       (call/cc (lambda (full) full))
       (set! promoted (format "one-shot before ~a, after a call/cc on top ~a"
                              before? (one-shot? k))))
     0)))

(define (c-f n) (if (fx= n 0) (c-thread!) (fx+ 1 (c-f (fx- n 1)))))

(c-f 1000)
(row "c-full-call/cc-on-top" promoted)

;; (d) In place: a deep recursion under a timer.
(define d-expiries 0)
(define d-sink 0)
(define d-kept #f)
(define d-link-bad 0)

(define (d-f n) (if (fx= n 0) 0 (fx+ 1 (d-f (fx- n 1)))))

(define (d-handler kind ticks)
  (case kind
    [(none) (lambda () (set! d-expiries (fx+ d-expiries 1)))]
    [(arm) (lambda () (set! d-expiries (fx+ d-expiries 1)) (set-timer ticks))]
    [(link)
     (lambda ()
       (set! d-expiries (fx+ d-expiries 1))
       (set! d-sink (stack-words! (#%$current-stack-link)))
       (set-timer ticks))]
    [(capture)
     (lambda ()
       (set! d-expiries (fx+ d-expiries 1))
       (call/1cc (lambda (k) (set! d-kept k)))
       (set-timer ticks))]
    [(walk)
     (lambda ()
       (set! d-expiries (fx+ d-expiries 1))
       (call/1cc (lambda (k) (set! d-sink (stack-words! k))))
       (set-timer ticks))]
    ;; Untimed: the link check inside the handler.
    [(check)
     (lambda ()
       (set! d-expiries (fx+ d-expiries 1))
       (let ([l (stack-words! (#%$current-stack-link))])
         (call/1cc
          (lambda (k)
            (unless (link-ok? l k) (set! d-link-bad (+ d-link-bad 1))))))
       (set-timer ticks))]
    [else (error 'd-handler "bad kind ~s" kind)]))

;; Runs (d-f depth) REPS times under KIND. Returns (ns expiries
;; wrong), wrong being the runs that did not give depth.
(define (d-run! ticks kind depth reps)
  (set! d-expiries 0)
  (timer-interrupt-handler (d-handler kind ticks))
  (unless (eq? kind 'none) (set-timer ticks))
  (let ([t0 (now-ns)])
    (let runs ([i 0] [wrong 0])
      (if (fx< i reps)
          (runs (fx+ i 1) (if (= (d-f depth) depth) wrong (+ wrong 1)))
          (let ([t (- (now-ns) t0)])
            (set-timer 0)
            (list t d-expiries wrong))))))

(define d-depth 1000000)
(define d-reps (if quick? 5 20))
(define d-ticks 10000)
(define d-wrong 0)

;; Each handler: 3 runs, median time. Expiries from the last run.
(define (d-median! kind)
  (let runs ([i 0] [times '()] [last '(0 0 0)])
    (if (= i 3)
        (cons (median times) (cadr last))
        (let ([r (d-run! d-ticks kind d-depth d-reps)])
          (set! d-wrong (+ d-wrong (caddr r)))
          (runs (+ i 1) (cons (car r) times) r)))))

;; Warm up.
(d-run! d-ticks 'none d-depth d-reps)

(let* ([base (d-median! 'none)]
       [arm (d-median! 'arm)]
       [link (d-median! 'link)]
       [cap (d-median! 'capture)]
       [walk (d-median! 'walk)]
       [chk (d-run! d-ticks 'check d-depth 2)]
       [ms (lambda (x) (exact->inexact (/ (car x) 1000000)))]
       [per (lambda (x) (if (> (cdr x) 0)
                            (exact->inexact (/ (- (car x) (car base)) (cdr x)))
                            'n/a))])
  (set! d-wrong (+ d-wrong (caddr chk)))
  (row "d-in-place" (format "depth ~a, ~a reps, N ~a, median of 3" d-depth d-reps d-ticks)
       "ms base/arm/link/capture/walk" (ms base) (ms arm) (ms link) (ms cap) (ms walk)
       "expiries arm/link/capture/walk" (cdr arm) (cdr link) (cdr cap) (cdr walk)
       "ns per expiry over base arm/link/capture/walk"
       (per arm) (per link) (per cap) (per walk))
  (check! "d-results" (= d-wrong 0) (format "recursions with a wrong result: ~a" d-wrong))
  (check! "d-link-walk-in-handler" (and (> (cadr chk) 0) (= d-link-bad 0))
          (format "~a expiries, ~a where link walk + top segment /= capture walk"
                  (cadr chk) d-link-bad)))

(exit (if failed? 1 0))
