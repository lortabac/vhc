;;; Times the loops of spike S3 (S06.T02), in the selftest.ss pattern
;;; of spikes/m2-bench. One process per (group, variant, root): run.sh
;;; starts it.
;;;
;;;   bench.ss GROUP VARIANT CFG MOD.so
;;;     GROUP    fast, slow, op or float (README.md, "Rows")
;;;     VARIANT  int groups: base, fx, guarded, base-score, nowrap,
;;;              guarded-tlv, fx-CLASS (the knights-arith breakdown)
;;;              or base-l3 (base against the level-3 runtime); float:
;;;              base (S3Float.ss: mandel-f.flsingle and mandel-d.base
;;;              rows) or noflsingle (mandel-f.noflsingle rows)
;;;     CFG      the config part of the float tags (rtl2, rtl3); "-"
;;;              for the int groups
;;;     MOD.so   the module, compiled against the root of the variant
;;; Some variants time only some rows (wanted-row?).
;;; Rows: each time row with -bytes, -gc and -gc-count (harness). base
;;; rows also get -slowshare and -ops (model.ss). Every loop result is
;;; checked against model.ss: the exact model, or the 61-bit one for
;;; fx.
;;; Env:
;;;   S3_SPIKE  this spike's dir (for model.ss)
;;;   M2_QUICK  1: quick sizes, max 256 (n/30)
;;;   M2_RUNS   counted rounds (default 5)
;;;   M2_WRONG  1: the first row expects a value off by one (a
;;;             negative test)
;;; Exit 0 ok. 1 wrong result, or a loop raised. 2 bad setup or any
;;; other error.
(load (string-append (or (getenv "M2_BENCH") ".") "/harness.ss"))
(import (m2-bench harness))
(load (string-append (or (getenv "S3_SPIKE") ".") "/model.ss"))

;;; Sizes: steps per timed call, full mode (README, "Method"). Quick
;;; mode: n/30, at least 256.

(define quick? (equal? (getenv "M2_QUICK") "1"))
(define (size n) (if quick? (max 256 (quotient n 30)) n))

(define n-fast (size 1000000))
(define n-tj (size 3000000))
(define n-ins-rounds (size 6000))
(define n-slow-base (size 300000))
(define n-op (size 3000000))
;; Mandelbrot rows (1024 pixels each).
(define n-rows (size 512))
(define n-cols 1024)

;;; One row

;; A row: tag, note, the loop's base name, the args after n (a
;; thunk: built once, before the timing), the iterations per call, and
;; the expected value (a thunk, run in the right model mode).
(define-record-type row (fields tag note name args n iters expected))

;; The module of the group, and the variant: set once by main.
(define module-name "")
(define variant "")

(define (string-in? s xs) (and (memp (lambda (x) (string=? x s)) xs) #t))

(define (proc name copy)
  (top-proc (string->symbol (string-append "main:" module-name "." name copy))))

(define wrong? (equal? (getenv "M2_WRONG") "1"))
(define first-row? #t)

;; Runs row r: the model's value (and counts, for base), then the
;; three copies with run-group.
(define (run-row! r runs chez)
  (reset-counts!)
  (set! fx-mode? (string=? variant "fx"))
  (let* ([want ((row-expected r))]
         [ops op-count]
         [slow slow-count]
         [want (if (and wrong? first-row?) (+ want 1) want)]
         [args ((row-args r))]
         [n (row-n r)]
         [copies (map (lambda (c)
                        (let ([p (proc (row-name r) c)])
                          (lambda () (apply p n args))))
                      '("A" "B" "C"))])
    (set! fx-mode? #f)
    (set! first-row? #f)
    (run-group (list (make-bench (row-tag r) (row-note r) want copies))
               (row-iters r) runs chez)
    (when (and (string=? variant "base") (> ops 0))
      (let ([share (fixed3 (/ slow ops))]
            [per (fixed3 (/ ops (row-iters r)))])
        (print-row (string-append (row-tag r) "-slowshare") chez share share share "ratio" 1
                   "share of int ops with a non-fixnum arg or raw result (model)")
        (print-row (string-append (row-tag r) "-ops") chez per per per "count" 1
                   "int ops per iteration (model)")))))

;; Does the variant time the row with this tag? The breakdown and
;; base-l3 variants: knights-arith only. nowrap in the op group: the
;; Int# + and - loops only.
(define (wanted-row? tag)
  (let ([has? (lambda (part)
                (let ([n (string-length part)])
                  (let loop ([i 0])
                    (cond
                      [(> (+ i n) (string-length tag)) #f]
                      [(string=? (substring tag i (+ i n)) part) #t]
                      [else (loop (+ i 1))]))))])
    (cond
      [(or (string-in? variant '("fx-arith" "fx-cmp" "fx-div" "fx-load" "fx-logic"))
           (string=? variant "base-l3"))
       (has? ".knights-arith.")]
      [(and (string=? variant "nowrap") (has? "s3.op."))
       (or (has? ".plus.") (has? ".minus."))]
      [else #t])))

;;; Inputs

(define (input name) (values->bytevector (input-values! name)))

;; The int rows of a kernel: tag "s3.GROUP.KERNEL.INPUT.VARIANT".
(define (int-tag group kernel inp)
  (string-append "s3." group "." kernel "." inp "." variant))

;;; fast

;; The knights rows (arith?: knights-arith).
(define (knights-rows arith?)
  (map (lambda (inp)
         (let ([v (input-values! (string-append "knights-" inp))])
           (make-row (int-tag "fast" (if arith? "knights-arith" "knights") inp)
                     (if arith?
                         "knights with no notElem: int ops only"
                         "per tile: divInt#/modInt#, 8 moves, bounds, notElem")
                     (if arith? "knightsArith" "knights")
                     (lambda ()
                       (list 0 (input (string-append "knights-" inp)) input-mask 8 0))
                     n-fast n-fast
                     (lambda ()
                       (periodic-sum! v n-fast
                                      (lambda (t)
                                        (loop-ops! 4)
                                        (knights-step arith? t 8)))))))
       '("seq" "rand")))

(define (knights-w-rows)
  (map (lambda (inp)
         (let ([v (input-values! (string-append "knights-" inp))])
           (make-row (int-tag "fast" "knights-w" inp)
                     "knights in Word#: quotWord#/remWord#, minusWord# wraps at the edge"
                     "knightsW"
                     (lambda ()
                       (list 0 (input (string-append "knights-" inp)) input-mask 8 0))
                     n-fast n-fast
                     (lambda ()
                       (periodic-sum! v n-fast
                                      (lambda (t)
                                        (loop-ops! 4)
                                        (knights-w-step (load-w (vector t) 0) (lit 8))))))))
       '("seq" "rand")))

;; No wide row for fx: the keys are not fixnums.
(define (tj-lookup-rows build build-wide)
  (map (lambda (inp)
         (let* ([wide? (string=? inp "wide")]
                [keys (input-values! (if wide? "tj-build-wide" "tj-build"))]
                [v (input-values! (string-append "tj-" inp))])
           (make-row (int-tag "fast" "tj-lookup" inp)
                     (if wide?
                         "lookupT, 4096 keys over the full 64-bit range"
                         "lookupT, keys 0..4095")
                     "tjLookup"
                     (lambda ()
                       (list 0
                             (input (string-append "tj-" inp))
                             input-mask
                             ((proc "tjNew" "") (if wide? build-wide build) tj-keys)
                             0))
                     n-tj n-tj
                     (lambda ()
                       (let ([t (build-tree keys)])
                         (reset-counts!)
                         (periodic-sum! v n-tj
                                        (lambda (k)
                                          (loop-ops! 4)
                                          (lookup-t k t))))))))
       (if (string=? variant "fx") '("seq" "rand") '("seq" "rand" "wide"))))

;; The rounds repeat every input-len / 256: sums one period, then
;; scales the sum and the counts.
(define (tj-insert-want v)
  (let* ([period (quotient input-len 256)]
         [parts (fold-left (lambda (acc r)
                             (let ([w (ins-round v (* 256 r))])
                               (loop-ops! (+ 3 (* 4 256)))
                               (cons w acc)))
                           '() (iota period))]
         [parts (reverse parts)]
         [whole (apply + parts)]
         [q (quotient n-ins-rounds period)]
         [rest (apply + (list-head parts (remainder n-ins-rounds period)))])
    (set! op-count (* op-count (/ n-ins-rounds period)))
    (set! slow-count (* slow-count (/ n-ins-rounds period)))
    (+ (* q whole) rest)))

(define (tj-insert-row)
  (let ([v (input-values! "ins-rand")])
    (make-row (int-tag "fast" "tj-insert" "rand")
              "per insert: insertT into a tree of up to 256 keys (and the walk)"
              "tjIns" (lambda () (list 0 (input "ins-rand") input-mask 0))
              n-ins-rounds (* 256 n-ins-rounds)
              (lambda () (tj-insert-want v)))))

(define (fast-rows)
  (append (knights-rows #f)
          (knights-rows #t)
          (knights-w-rows)
          (tj-lookup-rows (input "tj-build") (input "tj-build-wide"))
          (list (tj-insert-row))))

;;; slow

;; A Word64# argument as the variant takes it: the fx loops want a
;; fixnum, the low 61 bits.
(define (fx-arg v) (if (string=? variant "fx") (s61 v) v))

(define fnv-offset #xcbf29ce484222325)
(define mix-seed 42)

(define (slow-rows)
  ;; The fx loops are ~50x faster: 10x the steps, so a call is not too
  ;; short to time.
  (define n-slow (if (string=? variant "fx") (* 10 n-slow-base) n-slow-base))
  (append
   (list
    (make-row (int-tag "slow" "mix64" "ctr") "acc + rnd s i (VGen.hs): independent steps"
              "mixCtr" (lambda () (list 0 mix-seed 0)) n-slow n-slow
              (lambda () (mix-ctr n-slow (lit mix-seed))))
    (make-row (int-tag "slow" "mix64" "chain") "z <- mix64 z: a latency chain"
              "mixChain" (lambda () (list 1)) n-slow n-slow
              (lambda () (mix-chain n-slow (lit 1)))))
   (map (lambda (inp)
          (let ([v (input-values! (string-append "fnv-" inp))])
            (make-row (int-tag "slow" "fnv" inp)
                      (if (string=? inp "small")
                          "fnvI over Ints in [0, 1000)"
                          "fnvI over Ints in [-1000, 0)")
                      "fnv"
                      (lambda ()
                        (list 0 (input (string-append "fnv-" inp)) input-mask
                              (fx-arg fnv-offset)))
                      n-slow n-slow
                      (lambda () (fnv n-slow v (lit fnv-offset))))))
        '("small" "neg"))
   (map (lambda (inp)
          (let ([v (input-values! (string-append "swar-" inp))])
            (make-row (int-tag "slow" "swar" inp)
                      (cond
                        [(string=? inp "ascii") "measure_off_naive per word, ASCII text"]
                        [(string=? inp "utf8") "measure_off_naive per word, mixed UTF-8"]
                        [else "measure_off_naive per word, bytes < 0x10 (fixnum words)"])
                      "swar"
                      (lambda () (list 0 (input (string-append "swar-" inp)) input-mask 0))
                      n-slow n-slow
                      (lambda ()
                        (periodic-sum! v n-slow
                                       (lambda (w)
                                         (loop-ops! 4)
                                         (swar-step (load-w (vector w) 0))))))))
        '("ascii" "utf8" "low"))))

;;; op

;; (tag name model b word?): the per-op loops of S3Op.
(define op-table
  `(("times" "times" ,i* 12345 #f) ("plus" "plus" ,i+ 12345 #f)
    ("minus" "minus" ,i- 12345 #f) ("quot" "quot" ,iquot 7 #f) ("rem" "rem" ,irem 7 #f)
    ("ishl" "ishl" ,ishl 5 #f) ("ishra" "ishra" ,ishra 5 #f) ("ishrl" "ishrl" ,ishrl 5 #f)
    ("load" "load" ,(lambda (a b) a) 0 #f)
    ("shl-w" "shlW" ,wshl 5 #t) ("shrl-w" "shrlW" ,wshrl 5 #t)
    ("times-w" "timesW" ,w* 12345 #t) ("plus-w" "plusW" ,w+ 12345 #t)
    ("minus-w" "minusW" ,w- 3 #t) ("not-w" "notW" ,(lambda (a b) (wnot a)) 0 #t)
    ("load-w" "loadW" ,(lambda (a b) a) 0 #t)))

;; The inputs a variant times: no big for fx (not fixnums), the load
;; floors only for base and fx.
(define (op-inputs tag)
  (cond
    [(and (string-in? tag '("load" "load-w"))
          (not (string-in? variant '("base" "fx"))))
     '()]
    [(string=? variant "fx") '("fix")]
    [else '("fix" "big")]))

(define (op-row o inp)
  (let* ([tag (car o)] [name (cadr o)] [f (caddr o)] [b (cadddr o)]
         [word? (car (cddddr o))]
         [in-name (cond
                    [(string=? inp "fix") "op-fix"]
                    [word? "op-big-w"]
                    [else "op-big"])]
         [v (input-values! in-name)])
    (make-row (int-tag "op" tag inp)
              (if (string=? inp "fix")
                  "a in [1024, 2^20): fixnums"
                  "a beyond the fixnum range")
              name (lambda () (list 0 (input in-name) input-mask b 0))
              n-op n-op
              (lambda ()
                (periodic-sum! v n-op
                               (lambda (a)
                                 (loop-ops! 4)
                                 (if word?
                                     (word->int
                                      (wand (f (load-w (vector a) 0) b) (lit 1023)))
                                     (iand (f a b) 1023))))))))

(define (op-rows)
  (apply append
         (map (lambda (o) (map (lambda (inp) (op-row o inp)) (op-inputs (car o))))
              op-table)))

;;; float

(define (float-rows cfg)
  (let ([f-want (mandel-model #t n-cols n-rows)]
        [d-want (mandel-model #f n-cols n-rows)])
    (define (mrow tag note name want)
      (make-row tag note name (lambda () (list n-rows n-cols 0)) 0 want (lambda () want)))
    (if (string=? variant "noflsingle")
        (list (mrow (string-append "s3.float.mandel-f.noflsingle." cfg)
                    "mandel-f with the Float# ops as Double# ones: no flsingle"
                    "mandelFRows" d-want))
        (list (mrow (string-append "s3.float.mandel-f.flsingle." cfg)
                    "Mandelbrot in Float#, per z step" "mandelFRows" f-want)
              (mrow (string-append "s3.float.mandel-d.base." cfg)
                    "the same in Double#" "mandelDRows" d-want)))))

;;; Main

(define (main group var cfg so)
  (set! variant var)
  (unless (model-self-test!) (fail 2 "bench.ss: model self-test failed"))
  (let ([chez (chez-version)]
        [runs (env-count "M2_RUNS" 5)])
    (load-runtime!)
    (load-so! so)
    (set! module-name
          (cond
            [(string=? group "fast") "S3Fast"]
            [(string=? group "slow") "S3Slow"]
            [(string=? group "op") "S3Op"]
            [(string=? group "float") "S3Float"]
            [else (fail 2 (string-append "bench.ss: unknown group: " group))]))
    (let ([rows (cond
                  [(string=? group "fast") (fast-rows)]
                  [(string=? group "slow") (slow-rows)]
                  [(string=? group "op") (op-rows)]
                  [else (float-rows cfg)])])
      (for-each (lambda (r) (run-row! r runs chez))
                (filter (lambda (r) (wanted-row? (row-tag r))) rows)))))

;; bench.ss sizes - - -: the H rows of the sizes (run.sh prints them).
(define (print-sizes)
  (for-each (lambda (p) (print-h (car p) (number->string (cdr p))))
            `(("n-fast" . ,n-fast) ("n-tj" . ,n-tj) ("n-ins-rounds" . ,n-ins-rounds)
              ("n-slow" . ,n-slow-base) ("n-slow-fx" . ,(* 10 n-slow-base))
              ("n-op" . ,n-op) ("n-float-rows" . ,n-rows) ("n-float-cols" . ,n-cols)
              ("input-len" . ,input-len) ("tj-keys" . ,tj-keys))))

(run-main "bench.ss"
  (lambda (args)
    (unless (= (length args) 4)
      (fail 2 "usage: bench.ss GROUP VARIANT CFG MOD.so"))
    (if (string=? (car args) "sizes")
        (print-sizes)
        (apply main args))))
