;;; The programs of tests/run/main and tests/run/ghc against GHC
;;; 9.14.1: builds each one natively at each of its levels, runs it as
;;; trunk-check runs ours, and checks stdout (not with .ignore-stdout),
;;; the exit status and stderr against its files.
;;; Everything it writes is under build/run-main-ghc. Without GHC, or
;;; with a GHC other than 9.14.1, it prints a line and checks nothing,
;;; as show-oracle.ss does.
(import (chezscheme) (tests harness)
        (only (tests unit-util) ghc-bin slurp-or-empty sh-quote)
        (only (tests run-hs) run-capture-in timeout-command)
        (tests run-main))

(define dir "build/run-main-ghc")

;; The pinned GHC. Outputs (Show, error messages) can change between
;; versions.
(define wanted-version "9.14.1")

;; GHC's version, as text, or #f when GHC doesn't run.
(define (ghc-version)
  (let ([file (string-append dir "/ghc-version.txt")])
    (if (= 0 (system (string-append (ghc-bin) " --numeric-version >" file
                                    " 2>/dev/null")))
        (let* ([text (slurp-or-empty file)]
               [n (string-length text)])
          (if (and (> n 0) (char=? (string-ref text (- n 1)) #\newline))
              (substring text 0 (- n 1))
              text))
        #f)))

;; Builds program p at level into dir/<tag>/<P>/<P>. Returns the
;; status and GHC's output. The source path is the export's relative
;; one, since a .stderr can hold a call site with it. The executable
;; is named P, since getProgName prints it. p's .ghc-opts go after the
;; level's flag, as in export-main!.
(define (build! p level)
  (let* ([d (string-append dir "/" (car level) "/" p)]
         [src (program-dir p)]
         [own (string-append src "/" p)]
         ;; -rtsopts, as GHC's testsuite (mk/test.mk): VHC takes every
         ;; RTS option it knows (-K, -C) with no flag.
         [cmd (string-append
               (timeout-command) " 300 " (ghc-bin) " -package-env - --make -v0 -rtsopts"
               " " (cadr level)
               (apply string-append
                      (map (lambda (o) (string-append " " (sh-quote o)))
                           (program-ghc-opts p)))
               " -i" src
               (if (file-directory? own) (string-append " -i" own) "")
               " -tmpdir " (sh-quote (string-append d "/tmp"))
               " -outputdir " (sh-quote (string-append d "/ghc"))
               " -o " (sh-quote (string-append d "/" p))
               " " (sh-quote (string-append src "/" p ".hs")))])
    (system (string-append "rm -rf " (sh-quote d) " && mkdir -p " (sh-quote d) "/tmp "
                           (sh-quote d) "/cwd"))
    (let-values ([(status o e) (run-capture-in d cmd)])
      (values status (string-append o e)))))

;; Builds and runs p at level, and checks the run.
(define (check-program! p level)
  (let ([label (string-append p " at " (car level))]
        [d (string-append dir "/" (car level) "/" p)])
    (let-values ([(st text) (build! p level)])
      (check-equal! (string-append label ": GHC builds it") 0 st)
      (if (= st 0)
          (let* ([exe (string-append d "/" p)]
                 [cmd (run-command p exe (string-append d "/cwd") 60 d)]
                 [status (system cmd)])
            (check-equal! (string-append label ": runs as its files say") '()
                          (run-problems p status d)))
          (display text)))))

(system (string-append "rm -rf " dir " && mkdir -p " dir))

(let ([version (ghc-version)])
  (cond
    [(not version)
     (printf "run-main-ghc: skipped (no GHC: ~a)\n" (ghc-bin))]
    [(not (string=? version wanted-version))
     (printf "run-main-ghc: skipped (GHC ~a, not ~a: ~a)\n"
             version wanted-version (ghc-bin))]
    [else
     (printf "run-main-ghc: ghc ~a\n" version)
     (for-each (lambda (level)
                 (for-each (lambda (p) (check-program! p level))
                           (filter (lambda (p) (member level (program-levels p)))
                                   (main-programs))))
               main-levels)]))
