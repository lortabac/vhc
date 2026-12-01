;;; Times each Chez pass of one compile (spike S6, S06.T03). One run
;;; per process, as compile.ss compile (spikes/m2-bench), against a
;;; runtime root:
;;;   passes.ss --level 2|3 --cp0 off|once|default --name NAME --cfg CFG
;;;             --so OUT.so FORMS.ss
;;; Reads FORMS.ss, then compile-to-port into OUT.so with Chez's pass
;;; timing on (#%$enable-pass-timing). Trip: Chez's default.
;;; #%$enable-pass-timing, #%$clear-pass-stats and #%$pass-stats are
;;; Chez internals: the only way to get Chez's own pass times.
;;; Rows, runs 1, tag NAME.PASS.CFG:
;;;   PASS          CPU ms of the pass, inner passes left out
;;;   PASS-gc       GC CPU ms in it
;;;   PASS-bytes    bytes it allocated
;;; PASS is each of passes below (0 when it did not run: cp0 off has
;;; no cp0 nor cptypes), back (all other timed passes: the cpnanopass
;;; and register allocator passes), remainder (the compile's CPU minus
;;; all timed passes) and total (the compile's CPU, timing included).
;;; Plus NAME.chunks.CFG: the number of compiled chunks (cpvalid
;;; calls). compile-to-port compiles each top-level form separately,
;;; and the defines in a top-level let-syntax body are top-level forms
;;; (about 2 chunks per define).
;;; Pass timing costs a clock read around each pass of each chunk: the
;;; total is 1.2x to 1.9x a plain compile (README.md, Method), so the
;;; rows are shares, not times.
;;; Exit 0 ok, 2 bad arguments or any error.
(load (string-append (or (getenv "M2_BENCH") ".") "/harness.ss"))
(import (m2-bench harness))

;; The passes compile-file-help times (Chez 10.4.1 s/compile.ss), in
;; pipeline order.
(define passes
  '(expand cpvalid cp0 cptypes cpletrec cpcheck cpcommonize pfasl))

(define (usage)
  (fail 2 (string-append
           "usage: passes.ss --level 2|3 --cp0 off|once|default --name NAME"
           " --cfg CFG --so OUT.so FORMS.ss")))

;; As compile.ss's cp0-setting (spikes/m2-bench).
(define (cp0-setting s)
  (cond
    [(string=? s "off") (lambda (cp0 x) x)]
    [(string=? s "once") (lambda (cp0 x) (cp0 x))]
    [(string=? s "default") (run-cp0)]
    [else (usage)]))

;; The value of option name in args (name value ...). Usage error if
;; it is missing.
(define (option args name)
  (let ([m (memp (lambda (a) (string=? a name)) args)])
    (if (and m (pair? (cdr m)))
        (cadr m)
        (usage))))

(define (read-forms path)
  (unless (file-exists? path)
    (fail 2 (string-append "passes.ss: no such file: " path)))
  (call-with-input-file path
    (lambda (p)
      (let loop ([acc '()])
        (let ([x (read p)])
          (if (eof-object? x)
              (reverse acc)
              (loop (cons x acc))))))))

(define (time-ms t)
  (/ (+ (* (time-second t) 1000000000) (time-nanosecond t)) 1000000))

;; One pass stat: CPU ms, GC CPU ms, bytes.
(define-record-type stat
  (fields cpu gc bytes)
  (sealed #t))

(define zero-stat (make-stat 0 0 0))

(define (stat+ a b)
  (make-stat (+ (stat-cpu a) (stat-cpu b)) (+ (stat-gc a) (stat-gc b))
             (+ (stat-bytes a) (stat-bytes b))))

;; The stat of pass p in stats ((name . stat) ...), zero if it did not
;; run.
(define (pass-stat stats p)
  (let ([a (assq p stats)])
    (if a (cdr a) zero-stat)))

(define chez (chez-version))

(define (row1 tag show value unit note)
  (print-row tag chez (show value) (show value) (show value) unit 1 note))

(define (stat-rows name pass cfg st note)
  (let ([tag (string-append name "." pass "." cfg)])
    (row1 tag show-num (stat-cpu st) "ms" note)
    (row1 (string-append tag "-gc") show-num (stat-gc st) "ms" "GC CPU in it")
    (row1 (string-append tag "-bytes") show-num (stat-bytes st) "bytes"
          "allocated in it")))

(define (main args)
  (when (< (length args) 1) (usage))
  (let* ([level (opaque-int "--level" (option args "--level"))]
         [cp0 (option args "--cp0")]
         [cp0-proc (cp0-setting cp0)]
         [name (option args "--name")]
         [cfg (option args "--cfg")]
         [so (option args "--so")]
         [forms-path (list-ref args (- (length args) 1))])
    (unless (memv level '(2 3)) (usage))
    (load-runtime!)
    (let ([forms (read-forms forms-path)])
      (when (file-exists? so) (delete-file so))
      (collect (collect-maximum-generation))
      (#%$clear-pass-stats)
      (let* ([s (sample-thunk
                 (lambda ()
                   (parameterize ([optimize-level level]
                                  [generate-inspector-information #f]
                                  [generate-procedure-source-information #f]
                                  [run-cp0 cp0-proc]
                                  [#%$enable-pass-timing #t])
                     (call-with-port (open-file-output-port so)
                       (lambda (port) (compile-to-port forms port))))))]
             ;; ((name calls cpu gc-cpu bytes) ...)
             [raw (#%$pass-stats)]
             [chunks (let ([e (assq 'cpvalid raw)]) (if e (cadr e) 0))]
             [stats (map (lambda (e)
                           (cons (car e)
                                 (make-stat (time-ms (list-ref e 2))
                                            (time-ms (list-ref e 3))
                                            (list-ref e 4))))
                         raw)]
             [back (fold-left (lambda (acc e)
                                (if (memq (car e) passes) acc (stat+ acc (cdr e))))
                              zero-stat stats)]
             [timed (fold-left (lambda (acc e) (stat+ acc (cdr e))) zero-stat stats)]
             [total (make-stat (/ (sample-cpu-ns s) 1000000)
                               (/ (sample-gc-cpu-ns s) 1000000)
                               (sample-bytes s))])
        (for-each (lambda (p)
                    (stat-rows name (symbol->string p) cfg (pass-stat stats p)
                               "Chez pass CPU, inner passes left out"))
                  passes)
        (stat-rows name "back" cfg back "the other timed passes: cpnanopass and the rest")
        (stat-rows name "remainder" cfg
                   (make-stat (- (stat-cpu total) (stat-cpu timed))
                              (- (stat-gc total) (stat-gc timed))
                              (- (stat-bytes total) (stat-bytes timed)))
                   "compile CPU minus the timed passes")
        (stat-rows name "total" cfg total "compile-to-port CPU, pass timing on")
        (row1 (string-append name ".chunks." cfg) show-num chunks "count"
              "chunks compiled: cpvalid calls"))))
  (exit 0))

(guard (c [else
           (display "passes.ss: " (current-error-port))
           (display-condition c (current-error-port))
           (newline (current-error-port))
           (exit 2)])
  (main (cdr (command-line))))
