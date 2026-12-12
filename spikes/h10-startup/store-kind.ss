;;; store-kind.ss DIR
;;;
;;; Are the module objects (UNIT/Module.so, not the lib*.so natives) of
;;; the object tree DIR vfasl or plain fasl? Prints "vfasl" or "fasl".
;;; Exit 0, or 2 for a mixed or empty tree (the message on stderr).
;;;
;;; Spike code: not checked, simple style. The test of one file is
;;; vfasl-object? of tests/unit-util.sls, copied: a vhc-backend object
;;; is one fasl header, then vfasl entries only. Entry layout, in
;;; Chez 10.4.1's fasl format:
;;; - header: byte 0, "\0\0\0chez", version (uptr), machine (uptr),
;;;   then "(...)";
;;; - entry: situation byte, size (uptr), then size bytes: the
;;;   compression byte, the kind byte (100 fasl, 101 vfasl), the rest.

(define (fasl-entry-kinds path)
  (define (uptr p)
    (let loop ([n 0])
      (let ([k (get-u8 p)])
        (let ([n (+ (* n 128) (mod k 128))])
          (if (>= k 128) (loop n) n)))))
  (call-with-port (open-file-input-port path)
    (lambda (p)
      (when (eqv? (lookahead-u8 p) (char->integer #\#))
        (let skip-line () (unless (eqv? (get-u8 p) 10) (skip-line))))
      (let loop ([acc '()])
        (let ([ty (get-u8 p)])
          (cond
            [(eof-object? ty) (reverse acc)]
            [(= ty 0)
             (get-bytevector-n p 7)
             (uptr p)
             (uptr p)
             (let skip-to-paren ()
               (unless (eqv? (get-u8 p) (char->integer #\))) (skip-to-paren)))
             (loop (cons 'header acc))]
            [else
             (let* ([size (uptr p)]
                    [bv (get-bytevector-n p size)]
                    [kind (bytevector-u8-ref bv 1)])
               (loop (cons (case kind [(100) 'fasl] [(101) 'vfasl] [else 'other])
                           acc)))]))))))

(define (vfasl-object? path)
  (let ([ks (fasl-entry-kinds path)])
    (and (pair? ks) (eq? (car ks) 'header) (pair? (cdr ks))
         (for-all (lambda (k) (eq? k 'vfasl)) (cdr ks)))))

(define (starts-with? str prefix)
  (let ([n (string-length str)] [k (string-length prefix)])
    (and (>= n k) (string=? (substring str 0 k) prefix))))

(define (ends-with? str suffix)
  (let ([n (string-length str)] [k (string-length suffix)])
    (and (>= n k) (string=? (substring str (- n k) n) suffix))))

(define dir (cadr (command-line)))

;; Every UNIT/Module.so under dir.
(define files
  (apply append
         (map (lambda (u)
                (let ([ud (string-append dir "/" u)])
                  (if (file-directory? ud)
                      (map (lambda (f) (string-append ud "/" f))
                           (filter (lambda (f)
                                     (and (ends-with? f ".so")
                                          (not (starts-with? f "lib"))))
                                   (directory-list ud)))
                      '())))
              (directory-list dir))))

(define (count-vfasl)
  (length (filter vfasl-object? files)))

(cond
  [(null? files)
   (display "store-kind.ss: no module objects\n" (current-error-port))
   (exit 2)]
  [(= (count-vfasl) (length files)) (display "vfasl\n")]
  [(= (count-vfasl) 0) (display "fasl\n")]
  [else
   (display "store-kind.ss: a mix of vfasl and fasl objects\n" (current-error-port))
   (exit 2)])
