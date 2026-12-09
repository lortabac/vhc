;;; trunk-native CORE-DIR OBJ-DIR WORK-DIR: checks the objects of make
;;; trunk-build in OBJ-DIR, then prints the --native libraries a
;;; program needs, one per line, in load order.
;;; Run it from the repo root, as tools/trunk-hc.sh does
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
;;; failed store export, a missing or stale stamp or C library, an
;;; internal error.
(import (chezscheme)
        (only (tests unit-util) sh-quote)
        (only (tests trunk) work-problem)
        (only (tests run-main) stamp-problem native-libs)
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

(define status
  (guard (c [else
             (say! (if (condition? c) (condition->string c) "internal error"))
             2])
    (let ([args (command-line-arguments)])
      (if (= (length args) 3)
          (check (car args) (cadr args) (caddr args))
          (begin
            (say! "usage: trunk-native CORE-DIR OBJ-DIR WORK-DIR")
            2)))))

(flush-output-port (current-output-port))
(exit status)
