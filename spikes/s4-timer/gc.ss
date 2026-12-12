;;; Spike S4, part (4): collect-request-handler and guardians (D108).
;;; Usage:
;;;   scheme -q --optimize-level 2 --script gc.ss
;;; Each fact is one row on stdout: "G<TAB>name<TAB>value...". A row
;;; prints the values it saw, true or not.
;;; Exit:
;;;   0  ok
;;;   1  a fact D108 needs is false: (a), (c), (c2), or the guard
;;;      variant (an object kept in a local was reported, so (c)
;;;      proves nothing)
;;;   2  a bad argument
;;; Facts:
;;;   (a) a (collect) inside the handler runs
;;;   (b) the guardian is empty when the handler starts and has the
;;;       object after the handler's collect; a top-level (collect)
;;;       fills it without calling the handler
;;;   (c) an object re-registered inside the handler (through a helper
;;;       that keeps no reference) is reported again by a top-level
;;;       collection of its current generation, not by a younger one.
;;;       Guard: if the handler still holds it in a local, it is not
;;;       reported
;;;   (c2) D108's sequence in one handler call: collect, drain,
;;;       re-register through a helper, then a collection of the
;;;       object's generation after the first collect reports it, and
;;;       a younger one does not
;;;   (d) the disable count in the handler, and whether a timer expiry
;;;       in it waits until after it
;;;   (e) allocating past collect-trip-bytes in the handler: does it
;;;       enter the handler again?
;;;   (f) re-entering the handler's continuation after escaping out of
;;;       it, and the pending request after the escape
;;;   (g) a handler that does not collect: collections, and the KiB
;;;       allocated between its calls
;;; Spike code, not checked. #%$ names are Chez internals; the
;;; product reaches them through (vhc runtime prims) (spec §8.8).
(import (chezscheme))

(unless (null? (command-line-arguments))
  (display "usage: scheme -q --optimize-level 2 --script gc.ss\n" (current-error-port))
  (exit 2))

(define failed? #f)

(define (row name . vals)
  (display "G\t")
  (display name)
  (for-each (lambda (v) (display "\t") (display v)) vals)
  (newline))

;; check! NAME OK? VAL...: a row with ok or FAIL, then the values.
(define (check! name ok? . vals)
  (unless ok? (set! failed? #t))
  (apply row name (if ok? "ok" "FAIL") vals))

(define default-handler (collect-request-handler))

(define sink #f)

;; Allocates 16-slot vectors until (done?) or about 64 trips' worth
;; (i counts bytes, roughly: 128 per vector). They die at once.
(define (alloc-until! done?)
  (let loop ([i 0])
    (unless (or (done?) (> i (* 64 (collect-trip-bytes))))
      (set! sink (make-vector 16 i))
      (loop (+ i 128)))))

;; A fresh object, registered with G. Made in a procedure, so no
;; caller frame holds it.
(define (register-fresh! g)
  (g (list 'obj (random 1000))))

;; Takes every object from G and registers it again. Records the
;; generation of the last one. Keeps nothing after it returns.
(define last-gen -1)

(define (drain-and-register! g)
  (let loop ([n 0])
    (let ([x (g)])
      (if x
          (begin
            (set! last-gen (#%$generation x))
            (g x)
            (loop (+ n 1)))
          n))))

;; Does G report an object? Drops it, and keeps no reference.
(define (reported g)
  (if (g) 'reported 'not-reported))

;; (a), (b), (c)
(define g1 (make-guardian))
(define calls 0)
(define before-entry 'unset)
(define after-collect 'unset)
(define collections-in 0)
(define collections-out 0)

(register-fresh! g1)
(collect-request-handler
 (lambda ()
   (set! calls (+ calls 1))
   (when (= calls 1)
     ;; Should be empty: the collect has not run yet.
     (set! before-entry (if (g1) 'object 'empty))
     (set! collections-in (collections))
     (collect)
     (set! collections-out (collections))
     ;; Take it to see it, then put it back through the helper.
     (set! after-collect (if (> (drain-and-register! g1) 0) 'object 'empty)))))
(alloc-until! (lambda () (> calls 0)))
(collect-request-handler default-handler)
(check! "a-collect-in-handler-runs" (> collections-out collections-in)
        (format "collections ~a -> ~a" collections-in collections-out))
(check! "b-guardian-empty-at-entry" (eq? before-entry 'empty) before-entry)
(check! "b-guardian-full-after-collect" (eq? after-collect 'object) after-collect)

;; (c) The object is back in g1 at generation last-gen. A collection
;; of a younger generation must not report it; one of its own must.
(define gen-c last-gen)
(define younger
  (if (> gen-c 0)
      (begin (collect (- gen-c 1)) (reported g1))
      'n/a))
(collect gen-c)
(define own (reported g1))
(row "c-generation-after-handler" gen-c)
(check! "c-younger-collect-no-report" (and (memq younger '(not-reported n/a)) #t) younger)
(check! "c-own-gen-collect-reports" (eq? own 'reported) own)

;; (c2) The same, all in one handler call.
(define g5 (make-guardian))
(define calls-c2 0)
(define c2-first 'unset)
(define c2-gen -1)
(define c2-younger 'unset)
(define c2-own 'unset)

(register-fresh! g5)
(collect-request-handler
 (lambda ()
   (set! calls-c2 (+ calls-c2 1))
   (when (= calls-c2 1)
     (collect)
     (set! c2-first (if (> (drain-and-register! g5) 0) 'object 'empty))
     (set! c2-gen last-gen)
     (set! c2-younger
           (if (> c2-gen 0)
               (begin (collect (- c2-gen 1)) (reported g5))
               'n/a))
     (collect c2-gen)
     (set! c2-own (reported g5)))))
(alloc-until! (lambda () (> calls-c2 0)))
(collect-request-handler default-handler)
(check! "c2-in-handler-sequence"
        (and (eq? c2-first 'object)
             (and (memq c2-younger '(not-reported n/a)) #t)
             (eq? c2-own 'reported))
        (format "first collect: ~a; generation after it ~a; younger collect: ~a; ~a"
                c2-first c2-gen c2-younger
                (format "collect of generation ~a: ~a" c2-gen c2-own)))

;; (b) A top-level collect fills the guardian without the handler.
(define g2 (make-guardian))
(define called-b? #f)

(register-fresh! g2)
(collect-request-handler (lambda () (set! called-b? #t) (collect)))
(collect 0)
(define top-b (if (g2) 'object 'empty))
(collect-request-handler default-handler)
(row "b-top-level-collect" (format "guardian ~a, handler called ~a" top-b called-b?))

;; Guard variant of (c): the handler keeps the object in a local
;; across a collect of its generation. It must not be reported then.
;; After the local is gone it must be (so the object is fine).
(define g3 (make-guardian))
(define calls3 0)
(define held 'unset)
(define keep #f)

(register-fresh! g3)
(collect-request-handler
 (lambda ()
   (set! calls3 (+ calls3 1))
   (when (= calls3 1)
     (collect)
     (let ([x (g3)])
       (when x
         (g3 x)
         (collect (#%$generation x))
         (set! held (reported g3))
         ;; x is live up to here.
         (set! keep x))))))
(alloc-until! (lambda () (> calls3 0)))
(collect-request-handler default-handler)
(define gen3 (if keep (#%$generation keep) -1))
(set! keep #f)
(collect gen3)
(define freed3 (reported g3))
(check! "guard-local-not-reported" (eq? held 'not-reported) held)
(check! "guard-reported-after-local-gone" (eq? freed3 'reported) freed3)

;; (d) The disable count, and a timer expiry inside the handler.
(define dc-in -1)
(define fired? #f)
(define fired-in-handler 'unset)
(define calls4 0)

(define (spin n) (if (= n 0) 0 (+ 1 (spin (- n 1)))))

(collect-request-handler
 (lambda ()
   (set! calls4 (+ calls4 1))
   (when (= calls4 1)
     (set! dc-in (#%$tc-field 'disable-count (#%$tc)))
     (timer-interrupt-handler (lambda () (set! fired? #t)))
     (set-timer 10)
     (spin 100000)
     (set! fired-in-handler fired?))
   (collect)))
(alloc-until! (lambda () (> calls4 0)))
(collect-request-handler default-handler)
(spin 100000)
(define fired-after fired?)
(set-timer 0)
(row "d-disable-count-in-handler" dc-in)
(row "d-timer-fired-in-handler" fired-in-handler)
(row "d-timer-fired-after-handler" fired-after)

;; (e) Allocation past the trip inside the handler.
(define depth 0)
(define max-depth 0)
(define calls5 0)

(collect-request-handler
 (lambda ()
   (set! calls5 (+ calls5 1))
   (set! depth (+ depth 1))
   (set! max-depth (max max-depth depth))
   (when (= calls5 1)
     (let loop ([i 0])
       (when (< i (* 4 (collect-trip-bytes)))
         (set! sink (make-vector 16 i))
         (loop (+ i 128)))))
   (collect)
   (set! depth (- depth 1))))
(alloc-until! (lambda () (> calls5 0)))
(collect-request-handler default-handler)
(row "e-max-nesting" max-depth (format "trip bytes ~a" (collect-trip-bytes)))

;; (g) A handler that does not collect. The bytes allocated at each
;; call show when the request comes again.
(define calls7 0)
(define bytes7 '())
(define coll7-before 0)
(define coll7-after 0)

(collect-request-handler
 (lambda ()
   (set! calls7 (+ calls7 1))
   (set! bytes7 (cons (bytes-allocated) bytes7))))
(set! coll7-before (collections))
(alloc-until! (lambda () (> calls7 2)))
(set! coll7-after (collections))
(collect-request-handler default-handler)
(collect)
(row "g-no-collect-handler"
     (format "calls ~a, collections ~a -> ~a" calls7 coll7-before coll7-after)
     (format "KiB between calls ~a"
             (let loop ([bs (reverse bytes7)] [acc '()])
               (if (or (null? bs) (null? (cdr bs)))
                   (reverse acc)
                   (loop (cdr bs) (cons (quotient (- (cadr bs) (car bs)) 1024) acc))))))

(define (finish)
  (exit (if failed? 1 0)))

;; (f) Escape out of the handler, then try to go back in. It comes
;; last. Going back in brings back the handler's own exception
;; handlers, so a guard here would not see the error, and Chez is left
;; inside the rendezvous. So base-exception-handler gets the error,
;; and f-rows prints the rows and exits from there. It doesn't escape:
;; escaping breaks stdout ("not permitted on closed port").
(define hk #f)
(define calls6 0)
(define pending-after 'unset)

(define (f-rows reenter)
  (row "f-pending-after-escape" pending-after)
  (row "f-reenter" reenter)
  (finish))

(define (escape-from-handler!)
  (call/cc
   (lambda (out)
     (collect-request-handler
      (lambda ()
        (set! calls6 (+ calls6 1))
        (collect)
        (call/cc (lambda (k) (set! hk k)))
        (when (> calls6 1) (f-rows "handler-entered-again"))
        (when (eq? hk #f) (f-rows "returned"))
        (out #f)))
     (alloc-until! (lambda () (> calls6 0))))))

(collect)
(escape-from-handler!)
(collect-request-handler default-handler)
(set! pending-after #%$collect-request-pending)
(if hk
    (let ([k hk])
      (set! hk #f)
      (base-exception-handler
       (lambda (c)
         (f-rows (if (message-condition? c) (condition-message c) "other error"))))
      (k #f))
    (f-rows "handler-not-called"))
