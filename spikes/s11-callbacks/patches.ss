;;; Spike S11: the patches, as data. (patch-set mode here) gives, per
;;; library file, the edits load.ss applies before it evaluates the
;;; library. The last entry is callback.ss (the spike's library), from
;;; here, with the mode written in. The runtime itself only gets two
;;; export patches: the prototype needs nothing else changed.
;;; Modes (README, Method):
;;;   fixed        safe calls __collect_safe __errno between hooks,
;;;                callables __collect_safe __disable_interrupts, the
;;;                callback thread held weakly
;;;   plain-outer  fixed, but safe calls are plain __errno (Q2 (b))
;;;   no-disable   callables without __disable_interrupts (case 7's
;;;                negative)
;;;   strong-hold  the callback thread held strongly (case 8's
;;;                negative)
;;;   no-park      a callback thread that ends out of order returns at
;;;                once (the LIFO negative)
;;;   exit         fixed, case 5a only
;;;   os-thread    fixed, case 7's foreign OS thread only
;;;   os-thread-plain  plain-outer, the same
;;; bench.ss uses fixed.

;; ffi: the errno cache and its address, for the safe-call wrapper (the
;; T02 draft builds it as ffi's errno wrapper does).
(define ffi-patches
  '((exports errno-cell get-errno-address)))

;; sched: the callback thread's end finishes the thread itself (it
;; does not go through thread-exit!: it switches to the caller).
(define sched-patches
  '((exports finish-thread!)))

;; callback.ss: the mode.
(define (callback-patches mode)
  `((replace mode (define cb-mode 'fixed) (define cb-mode ',mode))))

;; (file . patches) per library, in load order. A file is under the
;; repo root; callback.ss is under here.
(define (patch-set mode here)
  (list (cons "vhc/runtime/ffi.sls" ffi-patches)
        (cons "vhc/runtime/sched.sls" sched-patches)
        (cons (string-append here "/callback.ss") (callback-patches mode))))
