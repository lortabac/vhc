;;; A module's Core read, split into the stages of read-core, then a
;;; fasl round trip of the value read (spike S6, M2 numbers,
;;; S06.T04). Runs against the product build, with bin/launch.ss's
;;; libdirs (numbers.sh):
;;;   core-read.ss NAME VCORE FASL-DIR NEG-VCORE
;;;   core-read.ss fresh NAME cmpon|cmpoff VCORE FASL-DIR
;;; NAME: the module's short name, for the tags. FASL-DIR: where the
;;; fasl files go. NEG-VCORE: a small module for the negative test.
;;;
;;; Read rows m2.read.NAME.STAGE, runs 1. STAGE is a step of
;;; read-core in vhc/backend/iface.sls, done here by hand with the
;;; same functions: bytes (read-file->bytevector), hash (fnv1a-64),
;;; decode (bytevector->string/strict), parse (read-core-text). all is
;;; read-core itself, in one call.
;;;   m2.read.NAME.STAGE           ms CPU
;;;   ...-wall                     ms wall
;;;   ...-alloc                    bytes allocated
;;;   ...-gc                       ms GC CPU (part of the time)
;;;   ...-gc-count                 collections
;;;   ...-peak                     maximum-memory-bytes (reset before)
;;;   m2.read.NAME.all-size        compute-size of the value read
;;; Fasl rows, CMP = cmpon (fasl-compressed #t) or cmpoff:
;;;   m2.fasl.NAME.write.CMP, m2.fasl.NAME.read.CMP   and the suffixes
;;;   m2.fasl.NAME.read.CMP-size       compute-size of the value read back
;;;   m2.fasl.NAME.size.CMP            fasl file size (bytes)
;;;   m2.check.fasl.NAME.equal.CMP     1: the value read back is equal
;;; m2.check.deep-equal.negative: 1 if the equality walk finds a one-char
;;; change in NEG-VCORE's text, and two parses of that text are equal.
;;; Else exit 1.
;;; fresh: a new process reads the fasl file first (nothing else in
;;; the heap), then read-core, then compares:
;;;   m2.fasl.NAME.fresh-read.CMP and the suffixes
;;;   m2.check.fasl.NAME.fresh-equal.CMP
;;;
;;; The value is a tree of YCHR records (nongenerative rtds), so
;;; fasl-read finds the same rtds, in the same process and in a fresh
;;; one: the record types are eq.
;;; Exit 0 ok, 1 the round trip or a check gave another value, 2 bad
;;; arguments, a read with diags, or any error.
(load (string-append (or (getenv "M2_BENCH") ".") "/harness.ss"))
(import (m2-bench harness)
        (only (vhc std) read-file->bytevector bytevector->string/strict)
        (only (vhc backend iface) fnv1a-64 read-core input-value input-diags)
        (only (vhc core read) read-core-text))

(define (usage)
  (fail 2 (string-append "usage: core-read.ss NAME VCORE FASL-DIR NEG-VCORE\n"
                         "       core-read.ss fresh NAME cmpon|cmpoff VCORE FASL-DIR")))

(define chez (chez-version))

(define (ms ns) (/ ns 1000000))

;; One row of a single process: value = min = max, runs 1.
(define (row1 tag show value unit note)
  (print-row tag chez (show value) (show value) (show value) unit 1 note))

;; The numbers of one timed step, without its value (so the value can
;; go when the caller drops it).
(define-record-type step
  (fields cpu-ns wall-ns bytes gc-ns gc-count peak)
  (sealed #t))

;; Runs thunk after a full collect, with the peak reset. Gives two
;; values: thunk's value and its step.
(define (timed thunk)
  (collect (collect-maximum-generation))
  (reset-maximum-memory-bytes!)
  (let* ([s (sample-thunk thunk)]
         [peak (maximum-memory-bytes)])
    (values (sample-value s)
            (make-step (sample-cpu-ns s) (sample-wall-ns s) (sample-bytes s)
                       (sample-gc-cpu-ns s) (sample-gc-count s) peak))))

;; The rows of one step: base (CPU ms) and its suffixes.
(define (step-rows base st note)
  (row1 base fixed3 (ms (step-cpu-ns st)) "ms" (string-append note ", CPU"))
  (row1 (string-append base "-wall") fixed3 (ms (step-wall-ns st)) "ms" "wall")
  (row1 (string-append base "-alloc") show-num (step-bytes st) "bytes" "allocated")
  (row1 (string-append base "-gc") fixed3 (ms (step-gc-ns st)) "ms"
        "GC CPU, part of the time row")
  (row1 (string-append base "-gc-count") show-num (step-gc-count st) "count"
        "collections")
  (row1 (string-append base "-peak") show-num (step-peak st) "bytes"
        "maximum-memory-bytes during the step"))

;; The value of the parse of text, read from path. Exit 2 on diags.
(define (parse-or-die path text)
  (let-values ([(v diags) (read-core-text path text)])
    (unless (and v (null? diags))
      (fail 2 (string-append "core-read.ss: " path ": the read has diags")))
    v))

;;; Equality

;; The accessors of the fields of rtd and its parents.
(define (rtd-accessors rtd)
  (let loop ([rtd rtd] [acc '()])
    (if rtd
        (let ([n (vector-length (record-type-field-names rtd))])
          (loop (record-type-parent rtd)
                (append (map (lambda (i) (record-accessor rtd i)) (iota n)) acc)))
        acc)))

;; Are x and y the same tree? Pairs, vectors, strings, bytevectors and
;; records (same rtd, eq) are walked; the rest is eqv?. A kind we do
;; not walk (an opaque record, a hashtable) is eqv?, so a copy of one
;; is a difference: the check fails rather than passes.
(define (deep-equal? x y)
  (let ([accs (make-eq-hashtable)])
    (define (accessors rtd)
      (or (hashtable-ref accs rtd #f)
          (let ([fs (rtd-accessors rtd)])
            (hashtable-set! accs rtd fs)
            fs)))
    (define (same? a b)
      (cond
        [(pair? a) (and (pair? b) (same? (car a) (car b)) (same? (cdr a) (cdr b)))]
        [(string? a) (and (string? b) (string=? a b))]
        [(bytevector? a) (and (bytevector? b) (bytevector=? a b))]
        [(vector? a)
         (and (vector? b) (= (vector-length a) (vector-length b))
              (let loop ([i 0])
                (or (= i (vector-length a))
                    (and (same? (vector-ref a i) (vector-ref b i)) (loop (+ i 1))))))]
        [(record? a)
         (and (record? b) (eq? (record-rtd a) (record-rtd b))
              (for-all (lambda (f) (same? (f a) (f b))) (accessors (record-rtd a))))]
        [else (eqv? a b)]))
    (same? x y)))

;; text with the letter before its last closing quote changed: a
;; one-char change inside a string, deep in the file.
(define (change-one-char text)
  (let loop ([i (- (string-length text) 1)])
    (cond
      [(< i 1) (fail 2 "core-read.ss: no string to change in the negative module")]
      [(and (char=? (string-ref text i) #\")
            (char-alphabetic? (string-ref text (- i 1))))
       (let ([c (string-ref text (- i 1))])
         (string-append (substring text 0 (- i 1))
                        (string (if (char=? c #\a) #\b #\a))
                        (substring text i (string-length text))))]
      [else (loop (- i 1))])))

;;; Steps

;; read-core's first steps, by hand: the bytes, their hash, their
;; decode. Gives the text and the step of each. The bytes are local
;; here, so they can go once the text is made, as in read-core.
(define (text-steps path)
  (let*-values ([(bytes bytes-st) (timed (lambda () (read-file->bytevector path)))]
                [(hash hash-st) (timed (lambda () (fnv1a-64 bytes)))]
                [(text decode-st)
                 (timed (lambda () (bytevector->string/strict bytes path)))])
    (values text bytes-st hash-st decode-st)))

;; read-core's steps, by hand, then the parse of the text. Gives the
;; step of each, in order.
(define (stage-steps path)
  (let*-values ([(text bytes-st hash-st decode-st) (text-steps path)]
                [(value parse-st) (timed (lambda () (parse-or-die path text)))])
    (list bytes-st hash-st decode-st parse-st)))

;; The read stages, then read-core in one call. Gives its value.
(define (read-rows name path)
  (let ([base (string-append "m2.read." name ".")])
    (for-each (lambda (stage note st) (step-rows (string-append base stage) st note))
              '("bytes" "hash" "decode" "parse")
              '("read-file->bytevector" "fnv1a-64 of the bytes"
                "bytevector->string/strict" "read-core-text")
              (stage-steps path))
    (let-values ([(in all-st) (timed (lambda () (read-core path)))])
      (let ([v (input-value in)])
        (unless (and v (null? (input-diags in)))
          (fail 2 (string-append "core-read.ss: " path ": the read has diags")))
        (step-rows (string-append base "all") all-st "read-core, one call")
        (row1 (string-append base "all-size") show-num (compute-size v) "bytes"
              "compute-size of the value read")
        v))))

;; The fasl file of name at cmp ("cmpon" or "cmpoff") in dir.
(define (fasl-path dir name cmp)
  (string-append dir "/" name "." cmp ".fasl"))

;; fasl-read of the file at path.
(define (fasl-read-file path)
  (call-with-port (open-file-input-port path) fasl-read))

;; fasl-write of v to dir, then fasl-read, at cmp: "cmpon"
;; (fasl-compressed #t) or "cmpoff". Exit 1 if the value read back
;; differs.
(define (fasl-rows name v dir cmp)
  (let ([base (string-append "m2.fasl." name ".")]
        [path (fasl-path dir name cmp)]
        [compressed (string=? cmp "cmpon")])
    (when (file-exists? path) (delete-file path))
    (let-values ([(unused w-st)
                  (timed (lambda ()
                           (parameterize ([fasl-compressed compressed])
                             (call-with-port (open-file-output-port path)
                                             (lambda (p) (fasl-write v p))))))])
      (step-rows (string-append base "write." cmp) w-st
                 (format #f "fasl-write to a file, fasl-compressed ~a" compressed))
      (row1 (string-append base "size." cmp) show-num (file-bytes path) "bytes"
            "fasl file size"))
    (let-values ([(w r-st) (timed (lambda () (fasl-read-file path)))])
      (step-rows (string-append base "read." cmp) r-st "fasl-read of the file")
      (row1 (string-append base "read." cmp "-size") show-num (compute-size w) "bytes"
            "compute-size of the value read back")
      (equal-row (string-append "m2.check.fasl." name ".equal." cmp) v w
                 "fasl round trip gives an equal tree (same rtds)"))))

;; The row tag: 1 if v and w are the same tree, else the row with 0,
;; then exit 1.
(define (equal-row tag v w note)
  (let ([same (if (deep-equal? v w) 1 0)])
    (row1 tag show-num same "bool" note)
    (unless (= same 1)
      (fail 1 (string-append "core-read.ss: " tag ": the trees differ")))))

;; The walk sees a one-char change, and two parses of one text are
;; equal. Exit 1 if not.
(define (negative-rows path)
  (let* ([text (bytevector->string/strict (read-file->bytevector path) path)]
         [first (parse-or-die path text)]
         [again (parse-or-die path text)]
         [changed (parse-or-die path (change-one-char text))])
    (unless (deep-equal? first again)
      (fail 1 "core-read.ss: two parses of one text are not equal"))
    (when (deep-equal? first changed)
      (fail 1 "core-read.ss: the walk missed a one-char change"))
    (row1 "m2.check.deep-equal.negative" show-num 1 "bool"
          "the walk finds a one-char change; two parses of one text are equal")))

;; Exit 2 unless the reader came from object files. With a stale .so,
;; Chez loads the source instead and says nothing: we would time the
;; source, not the objects.
(define (check-objects)
  (for-each (lambda (lib)
              (unless (library-object-filename lib)
                (fail 2 (format #f "core-read.ss: ~s loaded from source: run make build"
                                lib))))
            '((vhc std) (vhc backend iface) (vhc core read))))

;; Exit 2 unless each of files exists.
(define (check-files files)
  (for-each (lambda (f)
              (unless (file-exists? f)
                (fail 2 (string-append "core-read.ss: no such file: " f))))
            files))

;; core-read.ss NAME VCORE FASL-DIR NEG-VCORE
(define (probe-mode name path dir neg)
  (check-files (list path neg))
  (unless (file-directory? dir)
    (fail 2 (string-append "core-read.ss: no such dir: " dir)))
  (let ([v (read-rows name path)])
    (fasl-rows name v dir "cmpon")
    (fasl-rows name v dir "cmpoff"))
  (negative-rows neg))

;; core-read.ss fresh NAME CMP VCORE FASL-DIR: in a fresh process,
;; fasl-read of the probe's file before anything else, then read-core,
;; then the walk.
(define (fresh-mode name cmp path dir)
  (let ([fasl (fasl-path dir name cmp)]
        [base (string-append "m2.fasl." name ".fresh-read." cmp)])
    (unless (member cmp '("cmpon" "cmpoff")) (usage))
    (check-files (list path fasl))
    (let-values ([(w r-st) (timed (lambda () (fasl-read-file fasl)))])
      (step-rows base r-st "fasl-read in a fresh process, before read-core")
      (let ([v (input-value (read-core path))])
        (unless v
          (fail 2 (string-append "core-read.ss: " path ": the read has diags")))
        (equal-row (string-append "m2.check.fasl." name ".fresh-equal." cmp) v w
                   "a fresh process reads back an equal tree (same rtds)")))))

(define (main args)
  (check-objects)
  (cond
    [(and (= (length args) 5) (string=? (car args) "fresh"))
     (fresh-mode (list-ref args 1) (list-ref args 2) (list-ref args 3) (list-ref args 4))]
    [(= (length args) 4)
     (probe-mode (list-ref args 0) (list-ref args 1) (list-ref args 2) (list-ref args 3))]
    [else (usage)])
  (exit 0))

(main (command-line-arguments))
