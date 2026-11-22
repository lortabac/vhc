;;; The real bench/b projects, quick and offline (no cabal, no GHC):
;;; the pins and upstream.tsv rows (bench-suite.sh lint b), the files
;;; each project needs, no -threaded, no big tracked file. The 200-line
;;; workload rule is not checked.
(import (chezscheme) (tests harness) (tests unit-util))

(define vhc-git "git -c safe.directory=\"$PWD\"")

;; Runs cmd; checks it exits 0; its stdout.
(define (output what cmd)
  (let-values ([(status out err) (run-capture cmd)])
    (check-equal! (string-append what ": status 0") 0 status)
    (unless (= 0 status) (printf "~a stderr:\n~a" what err))
    out))

(define progs
  (split-lines (output "list b" (string-append bench-clean-env " sh tools/bench-suite.sh list b"))))
(check-equal! "bench/b: 8 projects" 8 (length progs))

(output "lint b" (string-append bench-clean-env " sh tools/bench-suite.sh lint b"))

;; Does a line of the file equal line (spaces around it dropped)?
(define (has-line? path line)
  (exists (lambda (l) (string=? line (trim l))) (split-lines (slurp path))))

(define (trim s)
  (let loop ([cs (string->list s)])
    (if (and (pair? cs) (char-whitespace? (car cs)))
        (loop (cdr cs))
        (let back ([r (reverse cs)])
          (if (and (pair? r) (char-whitespace? (car r)))
              (back (cdr r))
              (list->string (reverse r)))))))

(for-each
 (lambda (p)
   (let ([d (string-append "bench/b/" p "/")])
     (for-each
      (lambda (f)
        (check! (string-append "b/" p ": has " f) (file-exists? (string-append d f))))
      (list "SOURCE" "args" "expected/norm/stdout" "expected/norm/exit" "cabal.project"
            "cabal.project.freeze" (string-append p ".cabal")))
     (when (file-exists? (string-append d "args"))
       (let ([ls (split-lines (slurp (string-append d "args")))])
         (check! (string-append "b/" p ": args is one norm line")
                 (and (= 1 (length ls)) (starts-with? (car ls) "norm")))))
     (when (file-exists? (string-append d p ".cabal"))
       (check! (string-append "b/" p ": executable " p)
               (has-line? (string-append d p ".cabal") (string-append "executable " p))))))
 progs)

;; Our cabal files: the tracked .cabal files and every cabal.project.
(let ([files (output "cabal files"
                     (string-append vhc-git " ls-files 'bench/b/*.cabal' 'bench/b/*/cabal.project'"))])
  (check! "cabal files: some" (> (length (split-lines files)) 8))
  (check-equal! "no -threaded in our cabal files" ""
                (output "grep -threaded"
                        (string-append vhc-git " ls-files -z 'bench/b/*.cabal'"
                                       " 'bench/b/*/cabal.project'"
                                       " | xargs -0 grep -l -e -threaded || true"))))

(check-equal! "no tracked file under bench/b over 1 MB" ""
              (output "sizes"
                      (string-append vhc-git " ls-files -z bench/b | xargs -0 stat -c '%s %n'"
                                     " | awk '$1 > 1048576'")))
