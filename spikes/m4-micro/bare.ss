;;; Spike m4-micro (M4/S07.T03a): bench.ss's event part in plain Chez,
;;; with no runtime loaded: the cross-check. Our own timer handler
;;; counts the fires, which must stay 0.
;;; Usage: scheme --script bare.ss ROUNDS N
;;; Configs: armed (set-timer 2^50, set once) and none (the timer off
;;; for the run, then back). Shapes: call (N/10 ops), loop and alloc
;;; (N ops), the same code as in bench.ss. The same method too: one
;;; warm-up of each, ROUNDS rounds, the pairs rotated and ABBA inside
;;; a pair, a collect before each run, the monotonic clock.
;;; stdout: H rows, B rows (B bare CONFIG SHAPE ROUND NS BYTES GCS),
;;; T rows (T bare armed SHAPE ROUND TICKS 0 OPS). A failed check
;;; prints an H error row and exits 1.

(define args (command-line-arguments))
(define rounds (string->number (list-ref args 0)))
(define n (string->number (list-ref args 1)))

(define (now-ns)
  (let ([t (current-time 'time-monotonic)])
    (+ (* (time-second t) 1000000000) (time-nanosecond t))))

(define (fix3 x) (format "~,3f" (inexact x)))
(define (fix6 x) (format "~,6f" (inexact x)))

(define (rotate xs k)
  (let ([k (mod k (length xs))]) (append (list-tail xs k) (list-head xs k))))

(define (bad what v)
  (printf "H\terror\t~a\t~s\n" what v)
  (flush-output-port (current-output-port))
  (exit 1))

(define (bytes-so-far) (+ (bytes-deallocated) (bytes-allocated)))

(define (peek-timer) (let ([r (set-timer 0)]) (set-timer r) r))

(define (tri k) (quotient (* k (- k 1)) 2))

;; The shapes: the same as in bench.ss.
(define (call-shape k)
  ;; Its checksum is not a check (it gives (tri k) anyway); the 1000
  ;; ticks per call T check in rows.awk shows the calls ran.
  (let loop ([i 0])
    (if (fx= i k)
        (tri k)
        (begin
          (#%$event)
          (loop (fx+ i 1))))))

(define (loop-shape k)
  (let loop ([i 0] [acc 0])
    (if (fx= i k) acc (loop (fx+ i 1) (fx+ acc i)))))

(define alloc-cell (vector #f))

(define (alloc-shape k)
  (let loop ([i 0] [acc 0])
    (if (fx= i k)
        acc
        (begin
          (vector-set! alloc-cell 0 (cons i acc))
          (loop (fx+ i 1) (fx+ acc (car (vector-ref alloc-cell 0))))))))

;; The fires of our timer handler. A top-level counter set! by the
;; handler: plain script state, read after each run.
(define fires 0)
(timer-interrupt-handler (lambda () (set! fires (+ fires 1))))

(define (ops-of shape) (if (eq? shape 'call) (quotient n 10) n))

(define (go-of shape)
  (case shape
    [(call) call-shape]
    [(loop) loop-shape]
    [else alloc-shape]))

;; One timed run of shape in config: ns per op, bytes per op, GCs,
;; ticks (armed; #f for none).
(define (timed config shape)
  (let ([k (ops-of shape)] [go (go-of shape)])
    (collect)
    (let* ([b0 (bytes-so-far)] [g0 (collections)]
           [saved (if (eq? config 'armed) (peek-timer) (set-timer 0))]
           [t0 (now-ns)]
           [acc (go k)]
           [t1 (now-ns)]
           [ticks (if (eq? config 'armed)
                      (- saved (peek-timer))
                      (let ([left (set-timer 0)])
                        (set-timer saved)
                        (unless (= left 0)
                          (bad "bare: none: the timer was re-armed" left))
                        #f))]
           [g1 (collections)] [b1 (bytes-so-far)])
      (unless (= acc (tri k)) (bad "bare: checksum" acc))
      (unless (= fires 0) (bad "bare: a fire" fires))
      (values (/ (- t1 t0) k) (/ (- b1 b0) k) (- g1 g0) ticks))))

;; The pairs (config . shape), as bench.ss's units.
(define units
  (map (lambda (shape) (list (cons 'armed shape) (cons 'none shape))) '(call loop alloc)))

(printf "H\tgroup\tbare\n")
(printf "H\trounds\t~a\n" rounds)
(printf "H\tops\t~a\n" n)
(set-timer (expt 2 50))
(for-each (lambda (u) (for-each (lambda (j) (timed (car j) (cdr j))) u)) units)
(let loop ([r 1])
  (when (<= r rounds)
    (for-each
     (lambda (u)
       (for-each
        (lambda (j)
          (let-values ([(ns bytes gcs ticks) (timed (car j) (cdr j))])
            (printf "B\tbare\t~a\t~a\t~a\t~a\t~a\t~a\n" (car j) (cdr j) r (fix6 ns)
                    (fix3 bytes) gcs)
            (when ticks
              (printf "T\tbare\t~a\t~a\t~a\t~a\t0\t~a\n" (car j) (cdr j) r ticks
                      (ops-of (cdr j))))))
        (if (even? r) (reverse u) u)))
     (rotate units (- r 1)))
    (loop (+ r 1))))
(set-timer 0)
(flush-output-port (current-output-port))
