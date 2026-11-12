;; Minimal VHC runtime, following spec §8.1-8.3 (single capability).
(library (vhc rt)
  (export thunk? thunk-code thunk-s1 make-thunk1 make-thunk2 make-thunk3 make-thunk4
          thunk2-s2 thunk2-s2-set! thunk3-s2 thunk3-s3 thunk3-s2-set! thunk3-s3-set!
          thunk4-s2 thunk4-s3 thunk4-s4 thunk4-s2-set! thunk4-s3-set! thunk4-s4-set!
          force-thunk force force-field make-T T? T-c T-a T-y T-b T-c-set! T-a-set! T-y-set! T-b-set!
          wrap-s64 int+ int- int* int-quot int-rem int-mod
          vhc-start)
  (import (except (chezscheme) force))

  ;; §8.2: one record type per free-variable count, common parent `thunk`.
  ;; code: procedure (unevaluated) | blackhole record (evaluating) | #f (evaluated)
  ;; s1: first free variable, then update-list link, then the value.
  (define-record-type thunk (fields (mutable code) (mutable s1))
    (nongenerative vhc:thunk))
  (define-record-type thunk2 (parent thunk) (fields (mutable s2))
    (nongenerative vhc:thunk2) (sealed #t))
  (define-record-type thunk3 (parent thunk) (fields (mutable s2) (mutable s3))
    (nongenerative vhc:thunk3) (sealed #t))
  (define-record-type thunk4 (parent thunk) (fields (mutable s2) (mutable s3) (mutable s4))
    (nongenerative vhc:thunk4) (sealed #t))
  (define (make-thunk1 code fv1) (make-thunk code fv1))

  (define-record-type blackhole (fields owner) (nongenerative vhc:blackhole))
  (define the-blackhole (make-blackhole 'main-thread))  ; the main thread's blackhole

  ;; Per-capability cached head of the current thread's update list.
  (define upd-head #f)

  (define (force-thunk-slow t code)
    (if (blackhole? code)
        (error 'vhc "<<loop>>")
        (error 'vhc "frozen/resumed thunk: not implemented in this spike")))

  ;; §8.2 entry: claim, link, call code with (t fv1); update: pop, store, clear code,
  ;; then test the old state (waiters / resumed) after the writes.
  (define (force-thunk t)
    (let ([code (thunk-code t)])
      (cond
        [(not code) (thunk-s1 t)]
        [(procedure? code)
         (thunk-code-set! t the-blackhole)
         (let ([fv1 (thunk-s1 t)])
           (thunk-s1-set! t upd-head)
           (set! upd-head t)
           (let ([v (code t fv1)])
             (let ([state (thunk-code t)])
               (set! upd-head (thunk-s1 t))
               (thunk-s1-set! t v)
               (thunk-code-set! t #f)
               (if (eq? state the-blackhole)
                   v
                   (error 'vhc "waiters/resumed: not implemented in this spike")))))]
        [else (force-thunk-slow t code)])))

  (define-syntax force
    (syntax-rules ()
      [(_ e) (let ([v e]) (if (thunk? v) (force-thunk v) v))]))

  ;; Forcing a value read from a constructor field, with write-back (§8.2).
  (define-syntax force-field
    (syntax-rules ()
      [(_ get set obj) (let* ([o obj] [v (get o)])
                         (if (thunk? v) (let ([w (force-thunk v)]) (set o w) w) v))]))

  ;; The RBTree program's constructor (would be generated per module; here so the
  ;; record definition is shared).  Nullary E is fixnum 0.
  (define-record-type T (fields (mutable c) (mutable a) (mutable y) (mutable b))
    (nongenerative main:Main.T) (sealed #t))

  ;; §8.3: Int# is an exact integer in [-2^63, 2^63), fixnum fast path, wrap on slow path.
  (define (wrap-s64 r)
    (let ([m (logand r #xFFFFFFFFFFFFFFFF)])
      (if (>= m #x8000000000000000) (- m #x10000000000000000) m)))
  (define-syntax int+
    (syntax-rules () [(_ a b) (let ([r (+ a b)]) (if (fixnum? r) r (wrap-s64 r)))]))
  (define-syntax int-
    (syntax-rules () [(_ a b) (let ([r (- a b)]) (if (fixnum? r) r (wrap-s64 r)))]))
  (define-syntax int*
    (syntax-rules () [(_ a b) (let ([r (* a b)]) (if (fixnum? r) r (wrap-s64 r)))]))
  ;; quotInt#/remInt#: caller (base's `quot`/`rem`) already excluded 0 and minBound/-1.
  (define-syntax int-quot
    (syntax-rules ()
      [(_ a b) (let ([x a] [y b])
                 (if (and (fixnum? x) (fixnum? y)) (fxquotient x y) (wrap-s64 (quotient x y))))]))
  (define-syntax int-rem
    (syntax-rules ()
      [(_ a b) (let ([x a] [y b])
                 (if (and (fixnum? x) (fixnum? y)) (fxremainder x y) (remainder x y)))]))
  ;; modInt#, transcribed from GHC.Internal.Classes (branchless form)
  (define-syntax int-mod
    (syntax-rules ()
      [(_ a b) (let* ([x a] [y b] [r (int-rem x y)]
                      [yn (if (< y 0) 1 0)]
                      [c0 (fxand (if (< x 0) 1 0) (fxxor yn 1))]
                      [c1 (fxand (if (> x 0) 1 0) yn)]
                      [s (fx- 0 (fxand (fxior c0 c1) (if (= r 0) 0 1)))]
                      [k (logand s y)])
                 (int+ r k))]))

  ;; Timer armed even with one thread (§8.6, D126): the handler would check the
  ;; stack limit and preempt; here it only re-arms.
  ;; GC policy (VHC_GC):
  ;;   default: Chez's own (gen g collected every 4^g collections);
  ;;   young:   survivors of a minor GC stay in gen 0 (aging, against the
  ;;            nepotism of updated thunks), promoted every 4th minor GC;
  ;;            major GC when the old generation has doubled (GHC's -F2).
  ;; VHC_A: nursery size in MB (collect-trip-bytes; Chez's default is 8).
  (define (install-gc-policy!)
    (let ([policy (getenv "VHC_GC")] [trip (getenv "VHC_A")])
      (when trip (collect-trip-bytes (* 1024 1024 (string->number trip))))
      (when (and policy (string=? policy "young"))
        (unless (getenv "VHC_NOSTATIC") (collect (collect-maximum-generation) 'static))   ; start-up data is never copied again
        (let* ([base (bytes-allocated)]
               [floor (* 8 (collect-trip-bytes))]
               [threshold floor]
               [old 0])                     ; approx. bytes in generations >= 1
          (collect-request-handler
            (lambda ()
              (cond
                [(> (- (bytes-allocated) base) threshold)
                 (collect (collect-maximum-generation))
                 (set! old (- (bytes-allocated) base))
                 (when (getenv "VHC_GCDEBUG")
                   (fprintf (current-error-port) "major: live=~aMB\n" (quotient old 1000000)))
                 (set! threshold (max floor (* 2 old)))]
                [else
                 (collect 0 0)                ; survivors stay young (aging)
                 (let ([young (- (bytes-allocated) base old)])
                   (when (> young (quotient (collect-trip-bytes) 4))
                     (collect 0 1)            ; promote only when young survivors pile up
                     (set! old (- (bytes-allocated) base))))])))))))
  (define (time-msecs t) (+ (* 1000 (time-second t)) (quotient (time-nanosecond t) 1000000)))
  (define (vhc-start main)
    (install-gc-policy!)
    (timer-interrupt-handler (lambda () (set-timer 100000)))
    (set-timer 100000)
    (main 0)
    (when (getenv "VHC_STATS")
      (let ([st (statistics)])
        (fprintf (current-error-port)
                 "collections=~a allocated=~aMB maxmem=~aMB cpu=~ams gc-cpu=~ams\n"
                 (collections) (quotient (sstats-bytes st) 1000000)
                 (quotient (maximum-memory-bytes) 1000000)
                 (time-msecs (sstats-cpu st)) (time-msecs (sstats-gc-cpu st)))))))
