;;; Spike m4-micro (M4/S07.T03a): the export part. A top-level program:
;;; run.sh compiles it into R/c (compile-program) and runs the object
;;; with --program, one process per round. So nothing is compiled in
;;; the process before cold: its maker eval is the first eval there,
;;; as in a compiled VHC program whose first foreign-callable is a
;;; forkOS_entry fill.
;;; Usage: scheme --program export.so ROUND K LIB
;;;   ROUND  the round's number (for the C rows)
;;;   K      fills per kind (new-sig and cached)
;;;   LIB    the C helper (m4.c): its m4_slot is the export slot
;;; stdout: H rows, C rows (C export WHAT ROUND VALUE UNIT), M rows
;;; (M WHAT VALUE UNIT). A failed check prints an H error row and
;;; exits 1.
(import (chezscheme)
        (only (vhc runtime callback) register-foreign-export! pending-export-count)
        (only (vhc runtime prims) prims-variant))

(define args (command-line-arguments))
(define round-no (string->number (list-ref args 0)))
(define k (string->number (list-ref args 1)))
(define lib (list-ref args 2))

(define (now-ns)
  (let ([t (current-time 'time-monotonic)])
    (+ (* (time-second t) 1000000000) (time-nanosecond t))))

(define (fix3 x) (format "~,3f" (inexact x)))

(define (median xs)
  (let* ([v (list->vector (sort < xs))] [m (vector-length v)])
    (if (odd? m)
        (vector-ref v (quotient m 2))
        (/ (+ (vector-ref v (- (quotient m 2) 1)) (vector-ref v (quotient m 2))) 2))))

(define (bad what v)
  (printf "H\terror\t~a\t~s\n" what v)
  (flush-output-port (current-output-port))
  (exit 1))

;; The heap's size after two full collects (after the cold compile,
;; one is not enough: the new-sig row read -90 KB per fill).
(define (live-bytes)
  (collect (collect-maximum-generation))
  (collect (collect-maximum-generation))
  (bytes-allocated))

;; Signatures with a maker of their own each (a distinct Chez key),
;; none the cold one's ("io addr > void": (void uptr)).
(define fresh-sigs
  (let ([toks '("int8" "int16" "int32" "int64" "word8" "word16" "word32" "word64"
                "float" "double")])
    (append (map (lambda (t) (string-append "io addr " t " > void")) (cons "addr" toks))
            (map (lambda (t) (string-append "io " t " addr > void")) toks))))

(define slot-addr #f)

;; The export's function, forkOS_entry's shape. Never called.
(define (export-f a s) 0)

;; One forkOS_entry-style fill of the slot (cleared first): ns.
(define (fill! sig)
  (foreign-set! 'uptr slot-addr 0 0)
  (let* ([t0 (now-ns)]
         [ignored (register-foreign-export! "m4_slot" "m4_export" sig export-f)]
         [t1 (now-ns)])
    (unless (= 0 (pending-export-count)) (bad "export: pending" (pending-export-count)))
    (when (= 0 (foreign-ref 'uptr slot-addr 0)) (bad "export: slot empty" sig))
    (- t1 t0)))

;; The fills of sigs: their median in us, and the live bytes they add
;; per fill. The entries are locked and never freed, by design.
(define (fills sigs)
  (let* ([b0 (live-bytes)]
         [ts (map fill! sigs)]
         [b1 (live-bytes)])
    (values (/ (median ts) 1000) (/ (- b1 b0) (length sigs)))))

;; The objfile rows, as bench.ss's.
(define (objfile-rows)
  (for-each
   (lambda (l)
     (when (and (>= (length l) 2) (eq? (car l) 'vhc) (eq? (cadr l) 'runtime))
       (printf "H\tobjfile\t~s\t~a\n" l (library-object-filename l))))
   (library-list)))

(printf "H\tgroup\texport\n")
(printf "H\tround\t~a\n" round-no)
(printf "H\tops\t~a\n" k)
(printf "H\tprims-variant\t~a\n" prims-variant)
(load-shared-object lib)
(set! slot-addr (foreign-entry "m4_slot"))
(when (> k (length fresh-sigs)) (bad "export: K over the fresh signatures" k))
;; cold first: nothing was eval'd before it.
(let ([cold (fill! "io addr > void")])
  (let*-values ([(new-us new-bytes) (fills (list-head fresh-sigs k))]
                [(cached-us cached-bytes) (fills (make-list k "io addr > void"))])
    (printf "C\texport\tcold\t~a\t~a\tms\n" round-no (fix3 (/ cold 1000000)))
    (printf "C\texport\tnew-sig\t~a\t~a\tus\n" round-no (fix3 new-us))
    (printf "C\texport\tcached\t~a\t~a\tus\n" round-no (fix3 cached-us))
    (printf "M\texport-live-new-sig\t~a\tbytes/fill\n" (fix3 new-bytes))
    (printf "M\texport-live-cached\t~a\tbytes/fill\n" (fix3 cached-bytes))))
(objfile-rows)
(flush-output-port (current-output-port))
