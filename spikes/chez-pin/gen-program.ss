;;; The synthetic program of spec §9.1 (P/S07.T02).
;;;
;;; Run: scheme -q --script gen-program.ss LIBS FUNS DIR
;;; Writes into DIR (which must exist):
;;;   lNNN.ss       LIBS libraries (synth lNNN) of FUNS functions each
;;;   run.ss        (synth run), exports main, calls one function per
;;;                 library, so every library is invoked at start-up
;;;   main.ss       the program for the development packaging
;;;   boot-main.ss  the same for a boot file (sets scheme-start)
;;;   expect        the first two lines main prints for the arguments
;;;                 a b "c d", then "rc 13" (its exit code)
;;;   module.ss     one library form (synth module) of FUNS functions,
;;;   module.expect and the value of (fE 7): for T03 (threaded compile)
;;; LIBS = 0 gives the trivial program (no libraries; module.ss only
;;; if FUNS >= 2). Otherwise FUNS >= 2. The output depends only on
;;; LIBS and FUNS.
;;; Exit 2: bad arguments.
;;;
;;; The shape is a calibration, not the lost 2026-11 one: see README.md,
;;; "Packaging and start-up".

(import (chezscheme))

(define (fail msg)
  (display msg (current-error-port))
  (newline (current-error-port))
  (exit 2))

(define (count-arg s limit)
  (let ([n (string->number s)])
    (if (and n (integer? n) (exact? n) (>= n 0) (<= n limit))
        n
        (fail (format #f "gen-program: bad count: ~a" s)))))

;; fj is not exported when j mod 7 is 0 or 3 (about 2 in 7). This gives
;; about 7.3 MB of objects at 200 x 300, the spec's "7.4 MB".
(define (hidden? j)
  (let ([m (mod j 7)])
    (or (= m 0) (= m 3))))

(define (fun-name j) (string->symbol (format #f "f~a" j)))

(define (lib-name i) (string->symbol (format #f "l~3,'0d" i)))

;; The last exported function. FUNS >= 2, so f1 at worst.
(define (last-exported funs)
  (let loop ([j (- funs 1)])
    (if (hidden? j) (loop (- j 1)) j)))

;; f0 is the identity; fj calls f(j-1) while x < j. cp0 cannot fold
;; the chain, since x is not known.
(define (fun-def j)
  (if (= j 0)
      '(define (f0 x) x)
      `(define (,(fun-name j) x)
         (if (fx< x ,j)
             (,(fun-name (- j 1)) (fx+ x 1))
             (fx- x ,j)))))

;; What fj returns for x, read from the definition above (not from the
;; compiled code).
(define (fun-value j x)
  (cond
    [(= j 0) x]
    [(< x j) (fun-value (- j 1) (+ x 1))]
    [else (- x j)]))

(define (fun-defs funs) (map fun-def (iota funs)))

(define (exports funs)
  (map fun-name (filter (lambda (j) (not (hidden? j))) (iota funs))))

(define (lib-form i funs)
  `(library (synth ,(lib-name i))
     (export ,@(exports funs))
     (import (chezscheme))
     ,@(fun-defs funs)))

;; main reads the clock first: entry-ms is (real-time) at entry. It
;; counts from S_stats_init, which Sbuild_heap calls after the boot
;; files are registered, so it leaves out the first few ms. main
;; returns 10 + the number of arguments.
(define (run-form libs funs)
  (let ([last (if (= libs 0) 'f0 (fun-name (last-exported funs)))]
        [names (map lib-name (iota libs))])
    `(library (synth run)
       (export main)
       (import (chezscheme)
               ,@(map (lambda (n) `(rename (only (synth ,n) ,last) (,last ,n)))
                      names))
       (define (join strs)
         (if (null? strs)
             ""
             (fold-left (lambda (acc s) (string-append acc "|" s))
                        (car strs)
                        (cdr strs))))
       (define (main args)
         (let* ([entry (real-time)]
                [k (length args)]
                [v (+ ,@(map (lambda (n) `(,n k)) names))])
           (printf "args ~a\n" (join args))
           (printf "value ~a\n" v)
           (printf "entry-ms ~a\n" entry)
           (+ 10 k))))))

(define main-forms
  '((import (chezscheme) (synth run))
    (exit (main (command-line-arguments)))))

;; csug: a boot file must not start the program itself, it sets
;; scheme-start.
(define boot-main-forms
  '((import (chezscheme) (synth run))
    (suppress-greeting #t)
    (scheme-start (lambda args (exit (main args))))))

(define (write-forms dir file forms)
  (with-output-to-file (string-append dir "/" file)
    (lambda () (for-each pretty-print forms))
    'replace))

(define (write-lines dir file strs)
  (with-output-to-file (string-append dir "/" file)
    (lambda () (for-each (lambda (s) (display s) (newline)) strs))
    'replace))

(define (gen libs funs dir)
  (for-each (lambda (i)
              (write-forms dir (format #f "~a.ss" (lib-name i))
                           (list (lib-form i funs))))
            (iota libs))
  (write-forms dir "run.ss" (list (run-form libs funs)))
  (write-forms dir "main.ss" main-forms)
  (write-forms dir "boot-main.ss" boot-main-forms)
  ;; Three arguments, so k = 3.
  (let ([v (if (= libs 0) 0 (* libs (fun-value (last-exported funs) 3)))])
    (write-lines dir "expect"
                 (list "args a|b|c d" (format #f "value ~a" v) "rc 13")))
  (when (>= funs 2)
    (let ([e (last-exported funs)])
      (write-forms dir "module.ss"
                   (list `(library (synth module)
                            (export ,@(exports funs))
                            (import (chezscheme))
                            ,@(fun-defs funs))))
      (write-lines dir "module.expect"
                   (list (format #f "(~a 7) ~a" (fun-name e) (fun-value e 7)))))))

(let ([args (command-line-arguments)])
  (unless (= (length args) 3)
    (fail "usage: gen-program.ss LIBS FUNS DIR"))
  (let ([libs (count-arg (car args) 1000)]
        [funs (count-arg (cadr args) 100000)]
        [dir (caddr args)])
    (unless (or (= libs 0) (>= funs 2))
      (fail "gen-program: FUNS must be >= 2 when LIBS > 0"))
    (unless (file-directory? dir)
      (fail (format #f "gen-program: no directory: ~a" dir)))
    (gen libs funs dir)))
