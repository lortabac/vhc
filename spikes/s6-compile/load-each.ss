;;; Loads product .so files in order, each timed (spike S6, M2
;;; numbers, S06.T04). Runs against the build the objects were
;;; compiled with (numbers.sh: libdirs ROOT::build/obj:build/gen):
;;;   load-each.ss BASE SET NAME SO [NAME SO]...
;;; Rows, runs 1, for each NAME and for SET (all the files):
;;;   BASE.NAME            ms wall of the load (and module init)
;;;   BASE.NAME-cpu        ms CPU
;;;   BASE.NAME-alloc      bytes allocated
;;;   BASE.NAME-retained   heap after a full collect, minus before
;;; The runtime is loaded first (load-runtime!), untimed.
;;; Exit 0 ok, 2 bad arguments or a load failure.
(load (string-append (or (getenv "M2_BENCH") ".") "/harness.ss"))
(import (m2-bench harness))

(define (usage)
  (fail 2 "usage: load-each.ss BASE SET NAME SO [NAME SO]..."))

(define chez (chez-version))

(define (ms ns) (/ ns 1000000))

;; One row of a single process: value = min = max, runs 1.
(define (row1 tag show value unit note)
  (print-row tag chez (show value) (show value) (show value) unit 1 note))

;; Bytes in the heap after a full collect. bytes-allocated, not
;; current-memory-bytes (which counts whole segments: too coarse here).
(define (heap-after-collect)
  (collect (collect-maximum-generation))
  (bytes-allocated))

;; The rows of tag for wall and CPU ns, bytes and retained bytes.
(define (load-rows tag wall cpu bytes retained note)
  (row1 tag fixed3 (ms wall) "ms" (string-append note ", wall"))
  (row1 (string-append tag "-cpu") fixed3 (ms cpu) "ms" "CPU")
  (row1 (string-append tag "-alloc") show-num bytes "bytes" "allocated by the load")
  (row1 (string-append tag "-retained") show-num retained "bytes"
        "heap after a full collect minus before"))

;; (NAME SO NAME SO ...) -> ((NAME . SO) ...).
(define (pairs args)
  (cond
    [(null? args) '()]
    [(null? (cdr args)) (usage)]
    [else (cons (cons (car args) (cadr args)) (pairs (cddr args)))]))

(define (main args)
  (when (< (length args) 4) (usage))
  (let ([base (car args)]
        [set (cadr args)]
        [files (pairs (cddr args))])
    (load-runtime!)
    (let ([heap-start (heap-after-collect)])
      (let loop ([files files] [wall 0] [cpu 0] [bytes 0])
        (if (null? files)
            (load-rows (string-append base "." set) wall cpu bytes
                       (- (heap-after-collect) heap-start)
                       "load of all the files, in order")
            (let* ([heap0 (heap-after-collect)]
                   [s (load-so! (cdr (car files)))])
              (load-rows (string-append base "." (car (car files)))
                         (sample-wall-ns s) (sample-cpu-ns s) (sample-bytes s)
                         (- (heap-after-collect) heap0) "load of this .so")
              (loop (cdr files) (+ wall (sample-wall-ns s)) (+ cpu (sample-cpu-ns s))
                    (+ bytes (sample-bytes s)))))))
    (exit 0)))

(main (command-line-arguments))
