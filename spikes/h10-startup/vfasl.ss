;;; vfasl.ss SRC DST all|LIST [nocompress]
;;;
;;; Makes DST, a mirror of the object tree SRC. SRC has the layout of
;;; TRUNK_OBJ: UNIT/Module.so, .vbi, native libs, stamps.
;;; In DST some .so files are converted to vfasl (vfasl-convert-file,
;;; Chez's s/strip.ss). Every other file is a symlink to SRC.
;;; SRC is never written. SRC and DST must be absolute.
;;; DST must not exist, and SRC must have no symlinked dir (else
;;; exit 2: a swap in DST would act inside SRC).
;;;
;;; all: every module .so of SRC, one level down. A file whose name
;;; starts with "lib" (the native libs) is skipped.
;;; Else LIST is a file with one path per line, relative to SRC
;;; (UNIT/Module.so). Paths that are not in SRC are skipped.
;;; nocompress: the conversion runs under (fasl-compressed #f).
;;;
;;; stdout, tab separated:
;;;   conv REL BYTES-BEFORE BYTES-AFTER SECONDS
;;;   fail REL MESSAGE        the conversion raised; the symlink stays
;;;   info total N FAILED BYTES-BEFORE BYTES-AFTER SECONDS
;;; Exit 0, 1 if a conversion failed, 2 on a bad argument.
;;;
;;; Spike code: not checked, simple style.

(define args (cdr (command-line)))
(define src (car args))
(define dst (cadr args))
(define which (caddr args))
(define nocompress? (and (pair? (cdddr args)) (string=? (cadddr args) "nocompress")))

(define (ends-with? str suffix)
  (let ([n (string-length str)] [k (string-length suffix)])
    (and (>= n k) (string=? (substring str (- n k) n) suffix))))

(define (starts-with? str prefix)
  (let ([n (string-length str)] [k (string-length prefix)])
    (and (>= n k) (string=? (substring str 0 k) prefix))))

(define (now-s)
  (let ([t (current-time 'time-monotonic)])
    (+ (time-second t) (/ (time-nanosecond t) 1e9))))

(define (file-size path)
  (let* ([p (open-file-input-port path)]
         [n (file-length p)])
    (close-port p)
    n))

;; The .so files of a unit dir, not the native libs.
(define (module-so? f)
  (and (ends-with? f ".so") (not (starts-with? f "lib"))))

(define (sorted-files dir)
  (list-sort string<? (directory-list dir)))

;; Every UNIT/Module.so of src.
(define (all-modules)
  (apply append
         (map (lambda (u)
                (if (file-directory? (string-append src "/" u))
                    (map (lambda (f) (string-append u "/" f))
                         (filter module-so? (sorted-files (string-append src "/" u))))
                    '()))
              (sorted-files src))))

(define (list-file-modules path)
  (call-with-input-file path
    (lambda (p)
      (let loop ([acc '()])
        (let ([line (get-line p)])
          (cond
            [(eof-object? line) (reverse acc)]
            [(and (> (string-length line) 0) (file-exists? (string-append src "/" line)))
             (loop (cons line acc))]
            [else (loop acc)]))))))

(define wanted
  (if (string=? which "all") (all-modules) (list-file-modules which)))

(define (sh-ok? cmd)
  (= 0 (system cmd)))

(unless (and (starts-with? src "/") (starts-with? dst "/"))
  (display "vfasl.ss: SRC and DST must be absolute\n" (current-error-port))
  (exit 2))
(when (file-exists? dst)
  (display "vfasl.ss: DST exists\n" (current-error-port))
  (exit 2))
(unless (sh-ok? (string-append "mkdir -p '" dst "' && cp -rs '" src "'/. '" dst "'/"))
  (display "vfasl.ss: cannot mirror SRC\n" (current-error-port))
  (exit 2))
;; A symlinked dir in SRC would be copied as a link: no.
(unless (sh-ok? (string-append "test -z \"$(find '" dst "' -type l -xtype d)\""))
  (display "vfasl.ss: SRC has a symlinked dir\n" (current-error-port))
  (exit 2))

(define failed 0)
(define total-before 0)
(define total-after 0)

;; Converts rel to a temp file next to the link, then swaps it in. The
;; link is never written through.
(define (convert! rel)
  (let ([in (string-append src "/" rel)]
        [out (string-append dst "/" rel)]
        [tmp (string-append dst "/" rel ".tmp")])
    (let ([t0 (now-s)])
      (guard (c [else
                 (set! failed (+ failed 1))
                 (when (file-exists? tmp) (delete-file tmp))
                 (printf "fail\t~a\t~a\n" rel
                         (call-with-string-output-port
                           (lambda (p) (display-condition c p))))])
        (if nocompress?
            (parameterize ([fasl-compressed #f]) (vfasl-convert-file in tmp #f))
            (vfasl-convert-file in tmp #f))
        (delete-file out)
        (rename-file tmp out)
        (let ([before (file-size in)]
              [after (file-size out)]
              [secs (- (now-s) t0)])
          (set! total-before (+ total-before before))
          (set! total-after (+ total-after after))
          (printf "conv\t~a\t~a\t~a\t~a\n" rel before after secs))))))

(define t-all (now-s))
(for-each convert! wanted)
(printf "info\ttotal\t~a\t~a\t~a\t~a\t~a\n"
        (length wanted) failed total-before total-after (- (now-s) t-all))
(exit (if (= failed 0) 0 1))
