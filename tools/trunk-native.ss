;;; trunk-native CORE-DIR OBJ-DIR WORK-DIR: checks the objects of make
;;; trunk-build in OBJ-DIR, then prints the --native libraries a
;;; program needs, one per line, in load order.
;;; trunk-native --stubs CORE-DIR OBJ-DIR WORK-DIR PROG-OBJ OUT.so
;;; [LIB...] [-- CFLAG...]: builds OUT.so from the program's C stubs
;;; (PROG-OBJ/<unit>/*.capi.c), linked against the boot libraries LIB
;;; (those the first form printed), with the cc flags CFLAG, and prints
;;; OUT.so. No stubs: prints nothing. It checks no stamp: the caller
;;; has run the first form, which does. Cap 120 s. See
;;; build-main-stubs! in (tests run-main), D310.
;;; Run it from the repo root, as tools/trunk-lib.sh does
;;; (docs/backend.md "trunk-hc", D251).
;;;
;;; Same checks as trunk-check: every package stamp and C library
;;; stamp must be the key trunk-build would compute now. See
;;; stamp-problem and native-libs in (tests run-main), and D250 (5)
;;; and (7). The store is CORE-DIR/.. .
;;;
;;; WORK-DIR holds the files of the hashes. It is made if missing,
;;; never wiped. The rules of work-problem in (tests trunk) apply.
;;;
;;; Exit status: 0 and the libraries on stdout (maybe none), or 2 and
;;; the problem on stderr: usage, a bad WORK-DIR, no db or a bad one, a
;;; failed store export, a missing or stale stamp or C library, a
;;; failed stub library (--stubs), an internal error.
(import (chezscheme)
        (only (tests unit-util) sh-quote)
        (only (tests trunk) work-problem)
        (only (tests run-main) stamp-problem native-libs build-main-stubs!)
        (only (vhc cli) tool-say! condition->string))

(define (say! msg)
  (tool-say! "trunk-native" msg))

;; Prints the libraries or the problem. Returns the exit status.
(define (check core obj work)
  (cond
    [(work-problem core obj work) => (lambda (p) (say! p) 2)]
    [(not (= 0 (system (string-append "mkdir -p " (sh-quote work)))))
     (say! (string-append "cannot make WORK-DIR " work))
     2]
    [(stamp-problem core obj work) => (lambda (p) (say! p) 2)]
    [else
     (let-values ([(libs problem) (native-libs core obj work)])
       (cond
         [problem (say! problem) 2]
         [else
          (for-each (lambda (lib) (display lib) (newline)) libs)
          0]))]))

;; --stubs: builds out from the stubs of prog-obj, against libs, with
;; cflags. Returns the exit status.
(define (build-stubs core obj work prog-obj out libs cflags)
  (cond
    [(work-problem core obj work) => (lambda (p) (say! p) 2)]
    [(not (= 0 (system (string-append "mkdir -p " (sh-quote work)))))
     (say! (string-append "cannot make WORK-DIR " work))
     2]
    [else
     (let-values ([(lib problem) (build-main-stubs! core obj work prog-obj out libs cflags
                                                 120)])
       (cond
         [problem (say! problem) 2]
         [else
          (when lib (display lib) (newline))
          0]))]))

;; The usage message. Returns the exit status.
(define (usage)
  (say! "usage: trunk-native CORE-DIR OBJ-DIR WORK-DIR")
  (say! (string-append "usage: trunk-native --stubs CORE-DIR OBJ-DIR WORK-DIR"
                       " PROG-OBJ OUT.so [LIB...] [-- CFLAG...]"))
  2)

;; build-stubs on the arguments after --stubs: five paths, then the
;; libraries up to --, then the cc flags.
(define (stubs-args args)
  (let* ([rest (list-tail args 5)]
         [tail (member "--" rest)]
         [libs (if tail (list-head rest (- (length rest) (length tail))) rest)]
         [cflags (if tail (cdr tail) '())])
    (build-stubs (list-ref args 0) (list-ref args 1) (list-ref args 2) (list-ref args 3)
                 (list-ref args 4) libs cflags)))

(define status
  (guard (c [else
             (say! (if (condition? c) (condition->string c) "internal error"))
             2])
    (let ([args (command-line-arguments)])
      (cond
        [(and (pair? args) (string=? (car args) "--stubs"))
         (if (>= (length args) 6)
             (stubs-args (cdr args))
             (usage))]
        [(= (length args) 3) (check (car args) (cadr args) (caddr args))]
        [else (usage)]))))

(flush-output-port (current-output-port))
(exit status)
