;;; walk.ss EXE MODLIST [--check]
;;;
;;; Loads the fasl objects of a vhc-link executable one entry at a
;;; time, as Chez's load does. Times the fasl-read and the run of each
;;; entry apart. Stops before the trailer (the last fasl header), so
;;; main does not run.
;;;
;;; MODLIST: one line per module object, in load order:
;;;   LABEL SIZE SO
;;; SIZE is the .so size in bytes, SO its path.
;;; The exe is: a #! line, the runtime's objects, the module objects,
;;; the trailer. The runtime part is what is left over.
;;;
;;; stdout, tab separated:
;;;   seg LABEL ENTRIES BYTES READ-NS RUN-NS ALLOC
;;;       one per segment: runtime, then each module (LABEL as in
;;;       MODLIST), then "mods", the sum of the modules
;;;   info KEY VALUE
;;;       gc-count, total-ns, exe-bytes, trailer-offset, boundaries
;;;       (ok or bad), and with --check, segments (ok or bad)
;;; With --check, each module segment is also compared byte for byte
;;; with its .so. Exit 1 if a boundary or a segment is wrong.
;;;
;;; Spike code: not checked, simple style. It uses a Chez internal,
;;; ($make-load-binary: what load runs on each entry, s/7.ss
;;; do-load-binary). The clock calls add some overhead, so the shares
;;; matter more than the sum.
;;;
;;; What READ and RUN mean depends on the store. On plain fasl an entry
;;; is one top-level form: READ is the fasl-read, RUN runs it. On a
;;; vfasl object an entry is a whole module: READ is S_vfasl inside
;;; fasl-read (c/vfasl.c: unpack the image, intern the symbols, fix
;;; the code relocations), RUN is run-outer of the vector it gives
;;; (the module's top-level init). So the split is not the same on the
;;; two stores: compare read + run.

(define args (cdr (command-line)))
(define exe (car args))
(define modlist (cadr args))
(define check? (and (pair? (cddr args)) (string=? (caddr args) "--check")))

(define (now-ns)
  (let ([t (current-time 'time-monotonic)])
    (+ (* (time-second t) 1000000000) (time-nanosecond t))))

;; The words of a line, split on spaces.
(define (words line)
  (let loop ([cs (string->list line)] [cur '()] [acc '()])
    (cond
      [(null? cs)
       (reverse (if (null? cur) acc (cons (list->string (reverse cur)) acc)))]
      [(char=? (car cs) #\space)
       (loop (cdr cs) '()
             (if (null? cur) acc (cons (list->string (reverse cur)) acc)))]
      [else (loop (cdr cs) (cons (car cs) cur) acc)])))

;; The lines of MODLIST as lists of words.
(define mods
  (call-with-input-file modlist
    (lambda (p)
      (let loop ([acc '()])
        (let ([line (get-line p)])
          (cond
            [(eof-object? line) (reverse acc)]
            [(null? (words line)) (loop acc)]
            [else (loop (cons (words line) acc))]))))))

(define exe-bytes
  (let* ([p (open-file-input-port exe)]
         [n (file-length p)])
    (close-port p)
    n))

(define fasl-header (bytevector 0 0 0 0 99 104 101 122))  ; "\0\0\0\0chez"

;; Is the fasl header in bv at offset i?
(define (header-at? bv i)
  (let loop ([k 0])
    (cond
      [(= k (bytevector-length fasl-header)) #t]
      [(= (bytevector-u8-ref bv (+ i k)) (bytevector-u8-ref fasl-header k))
       (loop (+ k 1))]
      [else #f])))

;; The offset of the last fasl header: the trailer. It is small, so
;; only the end of the file is read.
(define trailer-start
  (let* ([p (open-file-input-port exe)]
         [len (min exe-bytes (* 8 1024 1024))]
         [base (- exe-bytes len)])
    (set-port-position! p base)
    (let ([bv (get-bytevector-n p len)])
      (close-port p)
      (let loop ([i (- len (bytevector-length fasl-header))])
        (cond
          [(< i 0) (error 'walk "no fasl header in the last 8 MB")]
          [(header-at? bv i) (+ base i)]
          [else (loop (- i 1))])))))

(define mods-bytes
  (fold-left (lambda (sum m) (+ sum (string->number (cadr m)))) 0 mods))

;; Segment 0 is the runtime, then the modules.
(define runtime-end (- trailer-start mods-bytes))
(define seg-count (+ 1 (length mods)))
(define labels (list->vector (cons "runtime" (map car mods))))

;; The offset where each segment starts.
(define starts
  (list->vector
   (cons 0
         (let loop ([ms mods] [pos runtime-end] [acc '()])
           (if (null? ms)
               (reverse acc)
               (loop (cdr ms)
                     (+ pos (string->number (cadr (car ms))))
                     (cons pos acc)))))))

(define (seg-size i)
  (if (= i 0)
      runtime-end
      (string->number (cadr (list-ref mods (- i 1))))))

(define entries (make-vector seg-count 0))
(define read-ns (make-vector seg-count 0))
(define run-ns (make-vector seg-count 0))
(define alloc (make-vector seg-count 0))
(define boundaries-ok? #t)

(define ip (open-file-input-port exe))

;; Skip the #! line.
(let loop ()
  (unless (eqv? (get-u8 ip) 10) (loop)))

(define run (#%$make-load-binary exe))

(collect)
(define gc0 (collections))
(define t-start (now-ns))

;; Reads and runs every entry before the trailer. seg is the segment
;; of the last entry.
(let walk ([seg 0])
  (let ([p0 (port-position ip)])
    (when (< p0 trailer-start)
      (let advance ([s seg])
        (cond
          [(and (< (+ s 1) seg-count) (>= p0 (vector-ref starts (+ s 1))))
           (advance (+ s 1))]
          [else
           (when (and (> s seg) (not (= p0 (vector-ref starts s))))
             (set! boundaries-ok? #f))
           (let* ([t0 (now-ns)]
                  [b0 (bytes-allocated)]
                  [x (fasl-read ip 'load '#())]
                  [t1 (now-ns)]
                  [t2 (now-ns)])
             (run x)
             (let ([t3 (now-ns)]
                   [b3 (bytes-allocated)])
               (vector-set! entries s (+ 1 (vector-ref entries s)))
               (vector-set! read-ns s (+ (vector-ref read-ns s) (- t1 t0)))
               (vector-set! run-ns s (+ (vector-ref run-ns s) (- t3 t2)))
               (vector-set! alloc s (+ (vector-ref alloc s) (- b3 b0)))
               (walk s)))])))))

(define t-end (now-ns))
(define gc1 (collections))
(unless (= (port-position ip) trailer-start)
  (set! boundaries-ok? #f))

(define (seg-line label n bytes r u a)
  (printf "seg\t~a\t~a\t~a\t~a\t~a\t~a\n" label n bytes r u a))

(define (sum-vec vec)
  (fold-left + 0 (vector->list vec)))

(let loop ([i 0])
  (when (< i seg-count)
    (seg-line (vector-ref labels i) (vector-ref entries i) (seg-size i)
              (vector-ref read-ns i) (vector-ref run-ns i) (vector-ref alloc i))
    (loop (+ i 1))))

(seg-line "mods"
          (- (sum-vec entries) (vector-ref entries 0))
          mods-bytes
          (- (sum-vec read-ns) (vector-ref read-ns 0))
          (- (sum-vec run-ns) (vector-ref run-ns 0))
          (- (sum-vec alloc) (vector-ref alloc 0)))

(printf "info\tgc-count\t~a\n" (- gc1 gc0))
(printf "info\ttotal-ns\t~a\n" (- t-end t-start))
(printf "info\texe-bytes\t~a\n" exe-bytes)
(printf "info\ttrailer-offset\t~a\n" trailer-start)
(printf "info\tboundaries\t~a\n" (if boundaries-ok? "ok" "bad"))

;; The number of module segments that differ from their .so (the third
;; word of the MODLIST line).
(define (count-bad-segments)
  (let ([ep (open-file-input-port exe)])
    (let loop ([i 1] [bad 0])
      (cond
        [(> i (length mods))
         (close-port ep)
         bad]
        [else
         (let* ([m (list-ref mods (- i 1))]
                [so (open-file-input-port (caddr m))]
                [want (get-bytevector-all so)])
           (close-port so)
           (set-port-position! ep (vector-ref starts i))
           (let* ([got (get-bytevector-n ep (bytevector-length want))]
                  [same? (and (bytevector? got) (bytevector=? got want))])
             (loop (+ i 1) (if same? bad (+ bad 1)))))]))))

(define bad-segments (if check? (count-bad-segments) 0))

(when check?
  (printf "info\tsegments\t~a\n" (if (= bad-segments 0) "ok" "bad")))

(exit (if (and boundaries-ok? (= bad-segments 0)) 0 1))
