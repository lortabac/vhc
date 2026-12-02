;;; Compiles or loads generated code outside vhc-backend, and times it
;;; (S06.T00). One run per process. Run it with common.sh's m2_scheme,
;;; against a runtime root (libdirs from m2_libdirs).
;;;
;;; compile --level 2|3 --cp0 off|once|default --trip default|MB
;;;         --tag BASE --so OUT.so [--preload SO]...
;;;         [--check SYM ARG EXPECTED] FORMS.ss
;;;   Reads the forms of FORMS.ss (the --dump-scheme shape). Compiles
;;;   them into OUT.so as write-object! in vhc/backend/main.sls does,
;;;   plus run-cp0 and collect-trip-bytes. Only compile-to-port is
;;;   timed. Rows, runs 1:
;;;     BASE           wall ms
;;;     BASE-cpu       CPU ms
;;;     BASE-alloc     bytes allocated
;;;     BASE-gc        GC real ms
;;;     BASE-gc-count  collections
;;;     BASE-peak      maximum-memory-bytes
;;;     BASE-retained  heap growth after a full collect, forms dropped
;;;     BASE-so        OUT.so bytes
;;;   --check: then loads the --preload SOs in order, then OUT.so, in
;;;   this process, and checks that (SYM ARG) = EXPECTED. SYM is the
;;;   bare name, with no |bars|.
;;; load --tag BASE [--check SYM ARG EXPECTED] SO...
;;;   Loads the SOs in order, each timed. Rows:
;;;     BASE-load        ms, all files
;;;     BASE-load-alloc  bytes, all files
;;;     BASE-retained    heap growth after a full collect
;;;     BASE.NAME-load   ms per file, if more than one SO
;;; merge FILE...
;;;   One row per tag over the row files (harness merge-rows).
;;;
;;; Exit 0 ok. 1 wrong result: --check gave another value, or raised.
;;; 2 bad arguments, missing file, load failure or any other error.
(load (string-append (or (getenv "M2_BENCH") ".") "/harness.ss"))
(import (m2-bench harness))

(define (usage)
  (fail 2 (string-append
           "usage: compile.ss compile --level 2|3 --cp0 off|once|default"
           " --trip default|MB --tag BASE --so OUT.so [--preload SO]..."
           " [--check SYM ARG EXPECTED] FORMS.ss\n"
           "       compile.ss load --tag BASE [--check SYM ARG EXPECTED] SO...\n"
           "       compile.ss merge FILE...")))

;; The pair of the string key in alist, or #f.
(define (string-assoc key alist)
  (assp (lambda (k) (string=? k key)) alist))

;; Splits args into options and the rest. Returns two values: a list
;; of (name . values), in order, and the rest. specs is ((name .
;; count) ...): the options and how many values each takes. An
;; unknown option or a missing value is a usage error.
(define (parse-options specs args)
  (let loop ([args args] [opts '()])
    (cond
      [(and (pair? args) (string-assoc (car args) specs))
       => (lambda (spec)
            (let ([k (cdr spec)])
              (when (< (length (cdr args)) k) (usage))
              (loop (list-tail (cdr args) k)
                    (cons (cons (car args) (list-head (cdr args) k)) opts))))]
      [(and (pair? args) (> (string-length (car args)) 2)
            (string=? (substring (car args) 0 2) "--"))
       (usage)]
      [else (values (reverse opts) args)])))

;; The values of each use of option name, in order.
(define (option-uses opts name)
  (map cdr (filter (lambda (o) (string=? (car o) name)) opts)))

;; The one value of the required option name. Usage error if it is
;; missing or given twice.
(define (option-value opts name)
  (let ([uses (option-uses opts name)])
    (if (= (length uses) 1)
        (car (car uses))
        (usage))))

(define chez (chez-version))

(define (ms ns) (/ ns 1000000))

;; One row of a single process: value = min = max, runs 1.
(define (row1 tag show value unit note)
  (print-row tag chez (show value) (show value) (show value) unit 1 note))

;; Heap bytes after a full collect.
(define (heap-after-collect)
  (collect (collect-maximum-generation))
  (current-memory-bytes))

;; Runs the --check of opts, if any: (SYM ARG) must be EXPECTED. A
;; raise in the call is a wrong result (exit 1).
(define (run-check! opts)
  (let ([uses (option-uses opts "--check")])
    (cond
      [(null? uses) (void)]
      [(> (length uses) 1) (usage)]
      [else
       (let* ([vs (car uses)]
              [sym (string->symbol (car vs))]
              [arg (opaque-int "check ARG" (cadr vs))]
              [expected (opaque-int "check EXPECTED" (caddr vs))]
              [label (format #f "~a ~a" sym arg)]
              [f (top-proc sym)]
              [got (guard (c [else
                              (fail 1 (string-append "m2-bench: " label ": raised: "
                                                     (condition-text c)))])
                     (f arg))])
         (check! label got expected))])))

;; All the data of the file path, in order.
(define (read-forms path)
  (unless (file-exists? path)
    (fail 2 (string-append "compile.ss: no such file: " path)))
  (call-with-input-file path
    (lambda (p)
      (let loop ([acc '()])
        (let ([x (read p)])
          (if (eof-object? x)
              (reverse acc)
              (loop (cons x acc))))))))

;; The run-cp0 value of the --cp0 option. Chez's default is
;; (lambda (cp0 x) (cp0 (cp0 x))): cp0 and cptypes twice (s/cmacros.ss
;; default-run-cp0). "off" also skips cptypes. cp0 is a string from
;; the command line: a spike, not worth a type.
(define (cp0-setting s)
  (cond
    [(string=? s "off") (lambda (cp0 x) x)]
    [(string=? s "once") (lambda (cp0 x) (cp0 x))]
    [(string=? s "default") (run-cp0)]
    [else (usage)]))

(define (compile-mode args)
  (let-values ([(opts rest)
                (parse-options '(("--level" . 1) ("--cp0" . 1) ("--trip" . 1)
                                 ("--tag" . 1) ("--so" . 1) ("--preload" . 1)
                                 ("--check" . 3))
                               args)])
    (unless (= (length rest) 1) (usage))
    (let* ([level (opaque-int "--level" (option-value opts "--level"))]
           [cp0 (option-value opts "--cp0")]
           [cp0-proc (cp0-setting cp0)]
           [trip (option-value opts "--trip")]
           [base (option-value opts "--tag")]
           [so (option-value opts "--so")]
           [preloads (map car (option-uses opts "--preload"))]
           [forms-path (car rest)])
      (unless (memv level '(2 3)) (usage))
      (unless (string=? trip "default")
        (let ([mb (opaque-int "--trip" trip)])
          (unless (> mb 0) (usage))
          (collect-trip-bytes (* mb 1024 1024))))
      (load-runtime!)
      (let* ([base-heap (heap-after-collect)]
             [forms (box (read-forms forms-path))])
        (when (file-exists? so) (delete-file so))
        (collect (collect-maximum-generation))
        (reset-maximum-memory-bytes!)
        ;; As write-object! in vhc/backend/main.sls, plus run-cp0.
        (let* ([s (sample-thunk
                   (lambda ()
                     (parameterize ([optimize-level level]
                                    [generate-inspector-information #f]
                                    [generate-procedure-source-information #f]
                                    [run-cp0 cp0-proc])
                       (call-with-port (open-file-output-port so)
                         (lambda (port) (compile-to-port (unbox forms) port))))))]
               [peak (maximum-memory-bytes)])
          (set-box! forms '())
          (let ([retained (- (heap-after-collect) base-heap)]
                [note (format #f "level ~a, cp0 ~a, trip ~a bytes" level cp0
                              (collect-trip-bytes))])
            (row1 base fixed3 (ms (sample-wall-ns s)) "ms"
                  (string-append "compile-to-port wall; " note))
            (row1 (string-append base "-cpu") fixed3 (ms (sample-cpu-ns s)) "ms"
                  "compile-to-port CPU")
            (row1 (string-append base "-alloc") show-num (sample-bytes s) "bytes"
                  "allocated by compile-to-port")
            (row1 (string-append base "-gc") fixed3 (ms (sample-gc-real-ns s)) "ms"
                  "GC real time, part of the time row")
            (row1 (string-append base "-gc-count") show-num (sample-gc-count s) "count"
                  "collections during the compile")
            (row1 (string-append base "-peak") show-num peak "bytes"
                  "maximum-memory-bytes during the compile, forms included")
            (row1 (string-append base "-retained") show-num retained "bytes"
                  "heap after a full collect minus before the read")
            (row1 (string-append base "-so") show-num (file-bytes so) "bytes"
                  "object file size"))))
      (unless (null? (option-uses opts "--check"))
        (for-each load-so! preloads)
        (load-so! so)
        (run-check! opts))))
  (exit 0))

;; "dir/GHC.Base.so" -> "GHC.Base"
(define (so-name path)
  (let* ([base (path-last path)]
         [n (string-length base)])
    (if (and (> n 3) (string=? (substring base (- n 3) n) ".so"))
        (substring base 0 (- n 3))
        base)))

;; Loads the SOs in order, each after a (collect). Gives their samples,
;; in the same order.
(define (load-all sos)
  (let loop ([sos sos] [acc '()])
    (if (null? sos)
        (reverse acc)
        (begin
          (collect)
          (let ([s (load-so! (car sos))])
            (loop (cdr sos) (cons s acc)))))))

(define (load-mode args)
  (let-values ([(opts sos) (parse-options '(("--tag" . 1) ("--check" . 3)) args)])
    (when (null? sos) (usage))
    (let ([base (option-value opts "--tag")])
      (load-runtime!)
      (let* ([base-heap (heap-after-collect)]
             [samples (load-all sos)]
             [retained (- (heap-after-collect) base-heap)]
             [total (lambda (f) (fold-left (lambda (acc s) (+ acc (f s))) 0 samples))])
        (row1 (string-append base "-load") fixed3 (ms (total sample-wall-ns)) "ms"
              (format #f "load of ~a .so files, wall" (length sos)))
        (row1 (string-append base "-load-alloc") show-num (total sample-bytes) "bytes"
              "allocated by the loads")
        (row1 (string-append base "-retained") show-num retained "bytes"
              "heap after a full collect minus before the loads")
        (when (> (length sos) 1)
          (for-each (lambda (so s)
                      (row1 (string-append base "." (so-name so) "-load") fixed3
                            (ms (sample-wall-ns s)) "ms" "load of this .so, wall"))
                    sos samples)))
      (run-check! opts)))
  (exit 0))

(define (merge-mode files)
  (when (null? files) (usage))
  (merge-rows files)
  (exit 0))

(define (main args)
  (cond
    [(null? args) (usage)]
    [(string=? (car args) "compile") (compile-mode (cdr args))]
    [(string=? (car args) "load") (load-mode (cdr args))]
    [(string=? (car args) "merge") (merge-mode (cdr args))]
    [else (usage)]))

;; Any other error is exit 2. fail and check! exit by themselves.
(guard (c [else
           (display "compile.ss: " (current-error-port))
           (display-condition c (current-error-port))
           (newline (current-error-port))
           (exit 2)])
  (main (cdr (command-line))))
