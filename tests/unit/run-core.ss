;;; The programs of tests/run/core, end to end (S05.T03): hand-written
;;; Core compiled with bin/vhc-backend and run with bin/vhc-run.
;;;
;;; ghc-internal/ (small GHC.Internal.Types and GHC.Internal.Tuple) is
;;; compiled once. Each program is compiled against it (--iface-dir),
;;; at Chez's optimize-level 3 and 2, and runs with it (a second
;;; --obj). A dir's `order` file has one compile run per line, its
;;; files in that order. The root is main.vcore. `expected` is what
;;; vhc-run prints: the NAMEs are the text before " = " on each line,
;;; and they must be all of Main's top-level binders, so none goes
;;; untested. The status is 1 when a line has an exception or a panic,
;;; else 0. A dir under fail/ runs with no NAME: `expected` is then
;;; stderr, and the status 2. On a mismatch the test prints a diff.
(import (chezscheme) (tests harness) (tests unit-util)
        (only (tests core-util) words)
        (only (tests run-hs) top-occs sh-quote name-of distinct expected-status))

(define work "build/test-run-core")
(define root "tests/run/core")

(system (string-append "rm -rf " work " && mkdir -p " work))

;; The subdirs of dir that hold an order file, sorted.
(define (programs-in dir)
  (filter (lambda (d) (file-exists? (string-append dir "/" d "/order")))
          (list-sort string<? (directory-list dir))))

(define (vhc-backend args)
  (run-capture (string-append "timeout 300 " (scheme-bin) " --script bin/vhc-backend " args)))

(define (vhc-run args)
  (run-capture (string-append "timeout 120 " (scheme-bin) " --script bin/vhc-run " args)))

;; Compiles the files of dir into out at Chez's optimize-level level,
;; one run per line of its order file. iface-dirs: more dirs for the
;; imports.
(define (compile-dir! dir level out iface-dirs)
  (for-each
   (lambda (line)
     (let-values ([(st o e)
                   (vhc-backend
                    (string-append "compile --level " level " --out " out
                                   (apply string-append
                                          (map (lambda (d) (string-append " --iface-dir " d))
                                               iface-dirs))
                                   (apply string-append
                                          (map (lambda (f) (string-append " " dir "/" f))
                                               (words line)))))])
       (check-equal! (string-append dir ": compile at " level ": " line) '(0 "")
                     (list st e))))
   (split-lines (slurp (string-append dir "/order")))))

;; Checks text against the file expected. On a mismatch, writes text
;; next to the work files and prints a diff before the FAIL line.
(define (check-text! label expected text out)
  (let ([same? (string=? (slurp expected) text)])
    (unless same?
      (call-with-output-file out (lambda (p) (display text p)) 'replace)
      (system (string-append "diff -u " expected " " out)))
    (check! label same?)))

;;; ghc-internal

(define ghc-out (string-append work "/ghc-internal"))
(compile-dir! (string-append root "/ghc-internal") "3" ghc-out '())

;;; The programs

(define programs (remove "ghc-internal" (programs-in root)))

(check! "at least 5 programs" (>= (length programs) 5))

(for-each
 (lambda (p)
   (let* ([dir (string-append root "/" p)]
          [expected (string-append dir "/expected")]
          [lines (split-lines (slurp expected))]
          [names (map name-of lines)]
          [status (expected-status lines)])
     ;; A NAME may repeat here (not in tests/run/hs): share prints
     ;; viaCaf twice, to show a CAF runs once.
     (check-equal! (string-append p ": the NAMEs are Main's tops")
                   (top-occs (string-append dir "/main.vcore")) (distinct names))
     (for-each
      (lambda (level)
        (let ([out (string-append work "/" p "-" level)]
              [label (string-append p " at " level)])
          (compile-dir! dir level out (list ghc-out))
          (let-values ([(st o e)
                        (vhc-run (string-append "--obj " out " --obj " ghc-out " --core " dir
                                                "/main.vcore --"
                                                (apply string-append
                                                       (map (lambda (n)
                                                              (string-append " " (sh-quote n)))
                                                            names))))])
            (check-text! (string-append label ": stdout") expected o
                         (string-append out "/stdout"))
            (check-equal! (string-append label ": status") status st)
            (check-equal! (string-append label ": no stderr") "" e))))
      '("3" "2"))))
 programs)

;;; fail/

(define fails (programs-in (string-append root "/fail")))

(check! "at least 1 fail case" (>= (length fails) 1))

(for-each
 (lambda (f)
   (let ([dir (string-append root "/fail/" f)]
         [out (string-append work "/fail-" f)])
     (compile-dir! dir "3" out (list ghc-out))
     (let-values ([(st o e)
                   (vhc-run (string-append "--obj " out " --obj " ghc-out " --core " dir
                                           "/main.vcore"))])
       (check-text! (string-append "fail/" f ": stderr") (string-append dir "/expected") e
                    (string-append out "/stderr"))
       (check-equal! (string-append "fail/" f ": status 2") 2 st)
       (check-equal! (string-append "fail/" f ": no stdout") "" o))))
 fails)
