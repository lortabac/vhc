;;; The programs of tests/run/hs (S05.T04, D220), the GHC side only:
;;; each exports at each level, its .vcore reads, and it needs no
;;; module outside the 11 primitive ones. Its -- vhc-run: NAMEs are
;;; distinct top-level binders, and its .expected has one line per
;;; NAME, in order. make run-check compiles and runs them.
(import (chezscheme) (tests harness) (tests unit-util) (tests run-hs))

(define work "build/test-run-hs")

(system (string-append "rm -rf " work " && mkdir -p " work))

;;; vhc-run-names

(check-equal! "names: default" '("result") (vhc-run-names "module M where"))
(check-equal! "names: two" '("a" "b'") (vhc-run-names "-- vhc-run: a  b'"))
(check-equal! "names: CR" '("a") (vhc-run-names "-- vhc-run: a\r"))
(check-error! "names: none" (lambda () (vhc-run-names "-- vhc-run:")))
(check-error! "names: -- vhc: is out" (lambda () (vhc-run-names "-- vhc: -O0")))
(check-error! "names: typo" (lambda () (vhc-run-names "-- vhc-run a")))
(check-error! "names: VHC" (lambda () (vhc-run-names "-- VHC-RUN: a")))

;;; The set of programs

(define programs (run-programs))

(check! "at least 5 programs" (>= (length programs) 5))
(check-equal! "no .expected without a program" '() (orphan-expected))
(for-each (lambda (p)
            (check! (string-append p ": has .expected")
                    (file-exists? (string-append run-dir "/" p ".expected"))))
          programs)

;; xs sorted, each once.
(define (distinct xs)
  (let loop ([xs (list-sort string<? xs)] [acc '()])
    (cond
      [(null? xs) (reverse acc)]
      [(and (pair? acc) (string=? (car xs) (car acc))) (loop (cdr xs) acc)]
      [else (loop (cdr xs) (cons (car xs) acc))])))

;; The NAME of an expected line: the text before " = ", or the line.
(define (name-of line)
  (let loop ([i 0])
    (cond
      [(> (+ i 3) (string-length line)) line]
      [(string=? (substring line i (+ i 3)) " = ") (substring line 0 i)]
      [else (loop (+ i 1))])))

;;; Each program, at each level

;; The checks of program p, whose first line gave names.
(define (check-program p names)
  (check-equal! (string-append p ": NAMEs distinct") (length names)
                (length (distinct names)))
  (check-equal! (string-append p ": .expected has the NAMEs in order") names
                (map name-of (expected-lines p)))
  (for-each
   (lambda (level)
     (let ([label (string-append p " at " (car level))])
       (system (string-append "mkdir -p " work "/" (car level)))
       (let-values ([(st e paths cmd) (export-program! p level work)])
         (check-equal! (string-append label ": export") '(0 1) (list st (length paths)))
         (unless (= st 0) (printf "~a\n~a" cmd e))
         (when (= (length paths) 1)
           (let ([tops (top-occs (car paths))])
             (check-equal! (string-append label ": NAMEs are tops") '()
                           (filter (lambda (n) (not (member n tops))) names)))
           (check-equal! (string-append label ": only the 11") '()
                         (closed-set-problems (car paths)))))))
   run-levels))

(for-each
 (lambda (p)
   ;; A bad first line fails this program only.
   (let ([names (guard (c [else #f]) (program-names p))])
     (check! (string-append p ": good -- vhc-run: line") (pair? names))
     (when names (check-program p names))))
 programs)
