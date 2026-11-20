;;; In-process packaging steps for package.sh (P/S07.T02).
;;;
;;; Run: scheme -q --script package.ss MODE ARG...
;;;   info                            print VERSION, machine type and
;;;                                   threaded? (tab separated)
;;;   compile DIR LIBS OUT            compile gen-program's output in DIR
;;;   compile-inspector DIR LIBS OUT  the same, inspector information on
;;;   compile-defaults DIR LIBS OUT   the same, Chez's default settings
;;;   boot DIR LIBS ROUNDS OUT        make-boot-file DIR/prog.boot
;;;   vfasl DIR ROUNDS OUT            DIR/prog.boot to DIR/prog-vf.boot
;;; Timed modes write the elapsed time of each counted round to OUT, in
;;; ns, one per line: stdout gets compile-library's "compiling ..."
;;; lines. boot and vfasl do one warm-up round first (not written).
;;; compile does one round: package.sh runs fresh processes.
;;; Exit 2: bad arguments.

(import (chezscheme))

(define (fail msg)
  (display msg (current-error-port))
  (newline (current-error-port))
  (exit 2))

(define (count-arg s)
  (let ([n (string->number s)])
    (if (and n (integer? n) (exact? n) (>= n 0))
        n
        (fail (format #f "package: bad count: ~a" s)))))

(define (path dir file) (string-append dir "/" file))

(define (lib-file dir i ext) (path dir (format #f "l~3,'0d~a" i ext)))

(define (now-ns)
  (let ([t (current-time 'time-monotonic)])
    (+ (* (time-second t) 1000000000) (time-nanosecond t))))

;; The elapsed ns of (thunk), after a collect.
(define (timed thunk)
  (collect)
  (let ([t0 (now-ns)])
    (thunk)
    (- (now-ns) t0)))

;; One warm-up round, then rounds counted ones. Returns their times.
(define (timed-rounds rounds thunk)
  (timed thunk)
  (let loop ([i 0] [acc '()])
    (if (= i rounds)
        (reverse acc)
        (loop (+ i 1) (cons (timed thunk) acc)))))

(define (write-times out times)
  (with-output-to-file out
    (lambda () (for-each (lambda (t) (display t) (newline)) times))
    'replace))

;; The compile steps. The compiler settings come from the caller.
(define (compile-all dir libs)
  (parameterize ([compile-imported-libraries #f]
                 [library-directories (list (cons dir dir))])
    (for-each (lambda (i)
                (compile-library (lib-file dir i ".ss") (lib-file dir i ".so")))
              (iota libs))
    (compile-library (path dir "run.ss") (path dir "run.so"))
    (compile-program (path dir "main.ss") (path dir "main.so"))
    (compile-file (path dir "boot-main.ss") (path dir "boot-main.so"))))

;; Our settings (README): optimize-level 3, no inspector or procedure
;; source information. inspector? turns inspector information back on.
(define (compile-ours dir libs inspector?)
  (parameterize ([optimize-level 3]
                 [generate-inspector-information inspector?]
                 [generate-procedure-source-information #f])
    (compile-all dir libs)))

(define (compile-mode out thunk)
  (write-times out (list (timed thunk))))

;; The libraries in order, then run and boot-main. The boot header
;; names petite, so -b prog.boot loads it first.
(define (make-boot dir libs)
  (apply make-boot-file
         (path dir "prog.boot")
         '("petite")
         (append (map (lambda (i) (lib-file dir i ".so")) (iota libs))
                 (list (path dir "run.so") (path dir "boot-main.so")))))

(define (vfasl dir)
  (vfasl-convert-file (path dir "prog.boot") (path dir "prog-vf.boot")
                      '("petite")))

(define (info)
  (call-with-values scheme-version-number
    (lambda (a b c)
      (printf "~a.~a.~a\t~a\t~a\n" a b c (machine-type)
              (if (threaded?) "threaded" "non-threaded")))))

(let ([args (command-line-arguments)])
  (define (arg i) (list-ref args i))
  (define (want n)
    (unless (= (length args) n)
      (fail (format #f "package: ~a wants ~a arguments"
                    (car args) (- n 1)))))
  (when (null? args) (fail "usage: package.ss MODE ARG..."))
  (let ([mode (car args)])
    (cond
      [(string=? mode "info") (want 1) (info)]
      [(string=? mode "compile")
       (want 4)
       (let ([dir (arg 1)] [libs (count-arg (arg 2))])
         (compile-mode (arg 3) (lambda () (compile-ours dir libs #f))))]
      [(string=? mode "compile-inspector")
       (want 4)
       (let ([dir (arg 1)] [libs (count-arg (arg 2))])
         (compile-mode (arg 3) (lambda () (compile-ours dir libs #t))))]
      [(string=? mode "compile-defaults")
       (want 4)
       (let ([dir (arg 1)] [libs (count-arg (arg 2))])
         (compile-mode (arg 3) (lambda () (compile-all dir libs))))]
      [(string=? mode "boot")
       (want 5)
       (let ([dir (arg 1)] [libs (count-arg (arg 2))])
         (write-times (arg 4)
                      (timed-rounds (count-arg (arg 3))
                                    (lambda () (make-boot dir libs)))))]
      [(string=? mode "vfasl")
       (want 4)
       (let ([dir (arg 1)])
         (write-times (arg 3)
                      (timed-rounds (count-arg (arg 2))
                                    (lambda () (vfasl dir)))))]
      [else (fail (format #f "package: unknown mode: ~a" mode))])))
